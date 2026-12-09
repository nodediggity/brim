import BrimCore
import Cocoa

/// The Tokens view's chart card: its title and legend, then the plot and its footnote, or what there is instead.
final class ContextChartView: NSView {
    private let card = InspectorCardView()

    init() {
        super.init(frame: .zero)
        addPinned(card)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: ContextChartViewModel) {
        let legend = NSStackView.inspectorLegend(viewModel.legend.map { entry in
            switch entry.key {
            case let .part(part): (LegendSwatchView(.fill(.part(part))), entry.title)
            case .projected: (LegendSwatchView(.dashed), entry.title)
            }
        })
        let header = NSStackView.inspectorHeader(title: viewModel.title, trailing: legend)
        switch viewModel.content {
        case let .plot(plot):
            let view = ContextPlotView(plot, title: viewModel.title)
            card.setRows([header, view] + (plot.footnote.map { [Self.footnote($0)] } ?? []))
            // The plot's top inset holds what's drawn above it, so it replaces the gap under the header.
            card.stack.setCustomSpacing(0, after: header)
        case let .empty(text):
            let label = NSTextField.label(text, .body, color: .secondaryLabelColor)
            label.heightAnchor.constraint(equalToConstant: 120).isActive = true
            card.setRows([header, label])
        }
    }

    private static func footnote(_ footnote: ContextChartViewModel.Footnote) -> NSView {
        let (symbol, text, color): (String, String, NSColor) = switch footnote {
        case let .projection(text): ("circle.dotted", text, .secondaryLabelColor)
        case let .overflow(text): ("exclamationmark.triangle", text, .brimRed)
        }
        let icon = NSImageView(image: .symbol(symbol, pointSize: NSFont.preferredFont(forTextStyle: .callout).pointSize, weight: .regular) ?? NSImage())
        icon.contentTintColor = color
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .preferredFont(forTextStyle: .callout)
        label.textColor = color
        let row = NSStackView(views: [icon, label])
        row.spacing = 6
        row.alignment = .firstBaseline
        return row
    }
}

/// The plot, drawn from its view model: the axis column, the slots and their numbers. Each slot is its own
/// accessibility element.
final class ContextPlotView: NSView {
    private let plot: ContextChartViewModel.Plot
    private static let axisWidth: CGFloat = 52
    /// Room above the plot for the failed slot's label.
    private static let topInset: CGFloat = 12
    private static let numbersHeight: CGFloat = 24
    private static let plotHeight: CGFloat = 360 - numbersHeight
    private static let minimumSlots = 6

    init(_ plot: ContextChartViewModel.Plot, title: String) {
        self.plot = plot
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(title)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: Self.topInset + 360) }

    override func draw(_ dirtyRect: NSRect) {
        for mark in plot.axis { draw(mark) }
        for (index, slot) in plot.slots.enumerated() { draw(slot, in: frame(ofSlot: index)) }
    }

    override func layout() {
        super.layout()
        removeAllToolTips()
        for (index, slot) in plot.slots.enumerated() {
            if case .bar = slot { addToolTip(frame(ofSlot: index), owner: self, userData: nil) }
        }
    }

    override func accessibilityChildren() -> [Any]? {
        plot.slots.enumerated().map { index, slot in
            let element = NSAccessibilityElement()
            element.setAccessibilityRole(.staticText)
            element.setAccessibilityLabel(Self.accessibilityLabel(of: slot))
            element.setAccessibilityParent(self)
            element.setAccessibilityFrameInParentSpace(frame(ofSlot: index))
            return element
        }
    }

    // MARK: - Geometry, bottom up

    private var bottom: CGFloat { Self.numbersHeight }

    private func y(_ position: Double) -> CGFloat {
        bottom + Self.plotHeight * CGFloat(min(max(position, 0), 1))
    }

    private var slotWidth: CGFloat {
        (bounds.width - Self.axisWidth) / CGFloat(max(plot.slots.count, Self.minimumSlots))
    }

    /// The slot's column, from the plot's foot to its top.
    private func frame(ofSlot index: Int) -> NSRect {
        let width = slotWidth * 0.78
        let center = Self.axisWidth + slotWidth * (CGFloat(index) + 0.5)
        return NSRect(x: center - width / 2, y: bottom, width: width, height: Self.plotHeight)
    }

    // MARK: - Drawing

    private func draw(_ mark: ContextChartViewModel.AxisMark) {
        let (text, line, dashed): (NSColor, NSColor, Bool) = switch mark.style {
        case .size: (.secondaryLabelColor, .secondaryFill(0.6), false)
        case .critical: (.brimRed, .scaled(.brimRed, 0.8), true)
        case .warning: (.brimAmber, .scaled(.brimAmber, 0.8), true)
        case .zero: (.secondaryLabelColor, .secondaryFill(0.3), false)
        }
        let y = y(mark.position)
        let path = NSBezierPath()
        path.move(to: NSPoint(x: Self.axisWidth, y: y))
        path.line(to: NSPoint(x: bounds.maxX, y: y))
        path.lineWidth = 1
        if dashed { path.setLineDash([4, 4], count: 2, phase: 0) }
        line.setStroke()
        path.stroke()
        let label = NSAttributedString(string: mark.label, attributes: [.font: NSFont.monospacedDigits(.caption1), .foregroundColor: text])
        let size = label.size()
        label.draw(at: NSPoint(x: Self.axisWidth - 8 - size.width, y: y - size.height / 2))
    }

    private func draw(_ slot: ContextChartViewModel.Slot, in column: NSRect) {
        switch slot {
        case let .bar(bar):
            draw(bar, in: column)
            drawNumber(bar.number, in: column, bold: bar.totalLabel != nil, color: .labelColor)
        case let .failed(failed):
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: column, xRadius: 3, yRadius: 3).addClip()
            Stripes.draw(in: column)
            NSGraphicsContext.restoreGraphicsState()
            drawLabel(failed.label, centeredAt: NSPoint(x: column.midX, y: column.maxY + 10))
            drawNumber(failed.number, in: column, bold: false, color: .labelColor)
        case let .projected(projected):
            draw(projected, in: column)
            drawNumber(projected.number, in: column, bold: false, color: .secondaryLabelColor)
        }
    }

    private func draw(_ bar: ContextChartViewModel.Bar, in column: NSRect) {
        let total = bar.layers.reduce(0) { $0 + $1.height }
        let top = y(total)
        NSGraphicsContext.saveGraphicsState()
        Self.topRounded(NSRect(x: column.minX, y: bottom, width: column.width, height: top - bottom), radius: 3).addClip()
        var y = bottom
        for layer in bar.layers {
            let height = max(1, Self.plotHeight * CGFloat(min(layer.height, 1)) - 1)
            NSColor.part(layer.part).setFill()
            NSRect(x: column.minX, y: y, width: column.width, height: height).fill()
            y += height + 1
        }
        NSGraphicsContext.restoreGraphicsState()
        if let label = bar.totalLabel {
            let text = NSAttributedString(
                string: label, attributes: [.font: NSFont.monospacedDigits(.callout, weight: .bold), .foregroundColor: NSColor.labelColor])
            let size = text.size()
            let center = min(top + 12, column.maxY - 10)
            text.draw(at: NSPoint(x: column.midX - size.width / 2, y: center - size.height / 2))
        }
    }

    private func draw(_ projected: ContextChartViewModel.Projected, in column: NSRect) {
        let top = y(projected.height)
        let rect = NSRect(x: column.minX, y: bottom, width: column.width, height: top - bottom)
        if projected.overflowLabel != nil {
            NSGraphicsContext.saveGraphicsState()
            NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).addClip()
            let context = NSGraphicsContext.current?.cgContext
            context?.setAlpha(0.45)
            context?.beginTransparencyLayer(auxiliaryInfo: nil)
            Stripes.draw(in: rect)
            context?.endTransparencyLayer()
            NSGraphicsContext.restoreGraphicsState()
        }
        let outline = NSBezierPath(roundedRect: rect.insetBy(dx: 0.6, dy: 0.6), xRadius: 3, yRadius: 3)
        outline.lineWidth = 1.2
        outline.setLineDash([4, 3], count: 2, phase: 0)
        NSColor.scaled(projected.isAlarming ? .brimRed : .secondaryLabelColor, 0.8).setStroke()
        outline.stroke()
        if let label = projected.overflowLabel {
            drawLabel(label, centeredAt: NSPoint(x: column.midX, y: min(top + 10, column.maxY - 8)))
        }
    }

    private func drawLabel(_ text: String, centeredAt center: NSPoint) {
        let label = NSAttributedString(
            string: text, attributes: [.font: NSFont.textStyle(.caption1, weight: .semibold), .foregroundColor: NSColor.brimRed])
        let size = label.size()
        label.draw(at: NSPoint(x: center.x - size.width / 2, y: center.y - size.height / 2))
    }

    private func drawNumber(_ number: String, in column: NSRect, bold: Bool, color: NSColor) {
        let label = NSAttributedString(
            string: number, attributes: [.font: NSFont.monospacedDigits(.callout, weight: bold ? .bold : .regular), .foregroundColor: color])
        let size = label.size()
        label.draw(at: NSPoint(x: column.midX - size.width / 2, y: bottom - 14 - size.height / 2))
    }

    /// The bar under `point`'s exactness.
    private func toolTip(at point: NSPoint) -> String {
        for (index, slot) in plot.slots.enumerated() where frame(ofSlot: index).contains(point) {
            if case let .bar(bar) = slot { return bar.toolTip }
        }
        return ""
    }

    private static func topRounded(_ rect: NSRect, radius: CGFloat) -> NSBezierPath {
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

    private static func accessibilityLabel(of slot: ContextChartViewModel.Slot) -> String {
        switch slot {
        case let .bar(bar): bar.accessibilityLabel
        case let .failed(failed): failed.accessibilityLabel
        case let .projected(projected): projected.accessibilityLabel
        }
    }
}

extension ContextPlotView: NSViewToolTipOwner {
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        toolTip(at: point)
    }
}
