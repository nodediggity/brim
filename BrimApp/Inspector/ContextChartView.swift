import BrimCore
import Cocoa

/// The Tokens view's chart card: its title and legend, then the plot and its footnote, or what there is instead.
final class ContextChartView: NSView {
    let rise = BarRise()
    private let card = InspectorCardView()

    init() {
        super.init(frame: .zero)
        addPinned(card)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Updating what's shown, the bars that arrived rise.
    func display(_ viewModel: ContextChartViewModel, updating: Bool, motion: MotionPlayer) {
        let legend = NSStackView.inspectorLegend(
            viewModel.legend.map { entry in
                switch entry.key {
                case .part(let part): (LegendSwatchView(.fill(.part(part))), entry.title)
                case .projected: (LegendSwatchView(.dashed), entry.title)
                }
            })
        let header = NSStackView.inspectorHeader(title: viewModel.title, trailing: legend)
        switch viewModel.content {
        case .plot(let plot):
            let view = ContextPlotView(plot, rise: rise)
            card.setRows([header, view] + (plot.footnote.map { [Self.footnote($0)] } ?? []))
            // The plot's top inset holds what's drawn above it, so it replaces the gap under the header.
            card.stack.setCustomSpacing(0, after: header)
            rise.show(Set(plot.slots.compactMap(\.arrivedNumber)), updating: updating, on: view, with: motion)
        case .empty(let text):
            let label = NSTextField.label(text, .body, color: .secondaryLabelColor)
            label.heightAnchor.constraint(equalToConstant: 120).isActive = true
            card.setRows([header, label])
            rise.show([], updating: updating, on: label, with: motion)
        }
    }

    private static func footnote(_ footnote: ContextChartViewModel.Footnote) -> NSView {
        let (symbol, text, color): (String, String, NSColor) =
            switch footnote {
            case .projection(let text): ("circle.dotted", text, .secondaryLabelColor)
            case .failure(let text): ("exclamationmark.triangle", text, .brimRed)
            }
        let icon = NSImageView(
            image: .symbol(symbol, pointSize: NSFont.preferredFont(forTextStyle: .callout).pointSize, weight: .regular) ?? NSImage())
        icon.contentTintColor = color
        icon.hideFromAccessibility()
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
    private let rise: BarRise
    private static let axisWidth: CGFloat = 52
    /// Room above the plot for the failed slot's label.
    private static let topInset: CGFloat = 16
    private static let numbersHeight: CGFloat = 24
    private static let plotHeight: CGFloat = 360 - numbersHeight
    private static let minimumSlots = 6

    init(_ plot: ContextChartViewModel.Plot, rise: BarRise? = nil) {
        self.plot = plot
        self.rise = rise ?? BarRise()
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel(plot.accessibilityLabel)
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

    private lazy var slotElements = plot.slots.map { NSAccessibilityElement.text(Self.accessibilityLabel(of: $0), in: self) }

    override func accessibilityChildren() -> [Any]? {
        for (index, element) in slotElements.enumerated() { element.setAccessibilityFrameInParentSpace(frame(ofSlot: index)) }
        return slotElements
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
        let (text, line, dashed): (NSColor, NSColor, Bool) =
            switch mark.style {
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
        case .bar(let bar):
            drawRising(bar.number) { draw(bar, in: column, rising: $0) }
            drawNumber(bar.number, in: column, bold: bar.totalLabel != nil, color: .labelColor)
        case .failed(let failed):
            drawRising(failed.number) { height in
                let risen = NSRect(x: column.minX, y: column.minY, width: column.width, height: column.height * height)
                NSGraphicsContext.saveGraphicsState()
                NSBezierPath(roundedRect: risen, xRadius: 3, yRadius: 3).addClip()
                Stripes.draw(in: column)
                NSGraphicsContext.restoreGraphicsState()
                drawLabel(failed.label, in: failedLabelFrame(failed.label, in: column, rising: height))
            }
            drawNumber(failed.number, in: column, bold: false, color: .labelColor)
        case .projected(let projected):
            draw(projected, in: column)
            drawNumber(projected.number, in: column, bold: false, color: .secondaryLabelColor)
        }
    }

    /// Draws what `draw` draws at the height it has risen to, and as opaque as it has faded in.
    private func drawRising(_ key: String, _ draw: (CGFloat) -> Void) {
        let drawn = rise.drawn(key)
        guard drawn.opacity < 1, let context = NSGraphicsContext.current?.cgContext else { return draw(CGFloat(drawn.height)) }
        context.saveGState()
        context.setAlpha(drawn.opacity)
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        draw(CGFloat(drawn.height))
        context.endTransparencyLayer()
        context.restoreGState()
    }

    /// `rising` scales the bar from the plot's foot.
    private func draw(_ bar: ContextChartViewModel.Bar, in column: NSRect, rising: CGFloat) {
        let total = bar.layers.reduce(0) { $0 + $1.height }
        let top = bottom + (y(total) - bottom) * rising
        NSGraphicsContext.saveGraphicsState()
        NSBezierPath.topRounded(NSRect(x: column.minX, y: bottom, width: column.width, height: top - bottom), radius: 3).addClip()
        let frames = Self.layerFrames(heights: bar.layers.map(\.height), in: column, rising: rising)
        for (layer, frame) in zip(bar.layers, frames) {
            NSColor.part(layer.part).setFill()
            frame.fill()
        }
        NSGraphicsContext.restoreGraphicsState()
        if let label = bar.totalLabel {
            let text = NSAttributedString(
                string: label, attributes: [.font: NSFont.monospacedDigits(.callout, weight: .bold), .foregroundColor: NSColor.labelColor])
            text.draw(centeredAt: NSPoint(x: column.midX, y: min(top + 12, column.maxY - 10)))
        }
    }

    /// A bar's layers up from the column's foot, 1 point apart, the whole scaled from the foot by `rising`.
    static func layerFrames(heights: [Double], in column: NSRect, rising: CGFloat) -> [NSRect] {
        var y = column.minY
        return heights.map { share in
            let height = max(1, column.height * CGFloat(min(share, 1)) - 1)
            defer { y += height + 1 }
            return NSRect(x: column.minX, y: column.minY + (y - column.minY) * rising, width: column.width, height: height * rising)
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
        Self.label(text).draw(centeredAt: center)
    }

    private func drawLabel(_ text: String, in frame: NSRect) {
        Self.label(text).draw(at: frame.origin)
    }

    private static func label(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: NSFont.textStyle(.caption1, weight: .semibold), .foregroundColor: NSColor.brimRed])
    }

    /// Where a failed request's label is drawn, its bar risen to `rising` of the plot; `nil` for any other slot.
    func failedLabelFrame(ofSlot index: Int, rising: CGFloat = 1) -> NSRect? {
        guard plot.slots.indices.contains(index), case .failed(let failed) = plot.slots[index] else { return nil }
        return failedLabelFrame(failed.label, in: frame(ofSlot: index), rising: rising)
    }

    private func failedLabelFrame(_ text: String, in column: NSRect, rising: CGFloat) -> NSRect {
        let size = Self.label(text).size()
        return NSRect(x: column.midX - size.width / 2, y: column.minY + column.height * rising + 2, width: size.width, height: size.height)
    }

    private func drawNumber(_ number: String, in column: NSRect, bold: Bool, color: NSColor) {
        NSAttributedString(
            string: number, attributes: [.font: NSFont.monospacedDigits(.callout, weight: bold ? .bold : .regular), .foregroundColor: color]
        )
        .draw(centeredAt: NSPoint(x: column.midX, y: bottom - 14))
    }

    /// The bar under `point`'s exactness.
    private func toolTip(at point: NSPoint) -> String {
        for (index, slot) in plot.slots.enumerated() where frame(ofSlot: index).contains(point) {
            if case .bar(let bar) = slot { return bar.toolTip }
        }
        return ""
    }

    private static func accessibilityLabel(of slot: ContextChartViewModel.Slot) -> String {
        switch slot {
        case .bar(let bar): bar.accessibilityLabel
        case .failed(let failed): failed.accessibilityLabel
        case .projected(let projected): projected.accessibilityLabel
        }
    }
}

extension ContextPlotView: NSViewToolTipOwner {
    func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        toolTip(at: point)
    }
}

extension ContextChartViewModel.Slot {
    /// A request's number, once it has a bar or failed.
    fileprivate var arrivedNumber: String? {
        switch self {
        case .bar(let bar): bar.number
        case .failed(let failed): failed.number
        case .projected: nil
        }
    }
}
