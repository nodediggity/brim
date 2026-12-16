import BrimCore
import Cocoa

final class FocusView: NSStackView {
    var onAction: (SessionMenuItem.Action) -> Void = { _ in }
    var onOpenInspector: () -> Void = {}
    private(set) var renameField: RenameField?
    private var openInspectorButton: ActionButton? {
        arrangedSubviews.lazy.compactMap { ($0 as? OverflowCardView)?.openInspector }.first
    }

    convenience init(_ viewModel: FocusViewModel) {
        let card = SessionCardView(viewModel.session)
        var views: [NSView] = [card]
        switch viewModel.outlook {
        case let .overflow(overflow): views.append(OverflowCardView(overflow))
        case let .turnsLeft(turnsLeft): views.append(TurnsLeftCardView(turnsLeft))
        case nil: break
        }
        if let requests = viewModel.requests { views.append(RecentRequestsCardView(requests)) }
        self.init(views: views)
        arrangeAsColumn(spacing: 10)
        card.onAction = { [weak self] in self?.onAction($0) }
        renameField = card.renameField
        openInspectorButton?.onPress = { [weak self] in self?.onOpenInspector() }
    }
}

private final class TurnsLeftCardView: CardView, ShownElement {
    let elementKey: String? = "focus-turns-left"

    init(_ viewModel: TurnsLeftCardViewModel) {
        let clock = NSImageView(image: .symbol("clock.badge.questionmark", pointSize: 13, weight: .regular) ?? NSImage())
        clock.contentTintColor = .secondaryLabelColor
        let text = RollingNumberLabel(
            attributed: NSAttributedString(viewModel.text, font: .preferredFont(forTextStyle: .callout)), wraps: true, value: Double(viewModel.turns),
            key: "focus-turns")
        let row = NSStackView(views: [clock, text, ExactnessBadgeView(viewModel.badge)])
        row.spacing = 10
        super.init(row, insets: NSEdgeInsets(uniform: 12))
        toolTip = viewModel.toolTip
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

private final class OverflowCardView: CardView, ShownElement {
    let elementKey: String? = "focus-overflow"
    let openInspector: ActionButton

    init(_ viewModel: OverflowCardViewModel) {
        openInspector = ActionButton(title: viewModel.openInspectorTitle)
        openInspector.bezelStyle = .push
        openInspector.controlSize = .regular
        var lines: [NSView] = [NSTextField.label(viewModel.title, .headline)]
        if let needed = viewModel.needed {
            let line = PopoverLayout.wrapping(NSAttributedString(needed.text, font: .preferredFont(forTextStyle: .callout)))
            line.toolTip = needed.toolTip
            line.setAccessibilityLabel(needed.accessibilityLabel)
            lines.append(line)
            if let over = needed.over {
                let label = NSTextField.label(over, .callout, color: .brimRed)
                label.font = .textStyle(.callout, weight: .semibold)
                lines.append(label)
            }
        }
        if let unknown = viewModel.unknownNeeded {
            lines.append(PopoverLayout.wrapping(unknown, .callout, color: .secondaryLabelColor))
        }
        lines.append(StripedBarView(height: 10, cornerRadius: 3))
        if let advice = viewModel.advice {
            lines.append(PopoverLayout.wrapping(advice.text, .callout))
            lines.append(PopoverLayout.column(advice.tips.map { PopoverLayout.wrapping($0, .callout, color: .secondaryLabelColor) }, spacing: 3))
        }
        lines.append(NSStackView(views: [openInspector, PopoverLayout.flexibleSpace()]))
        super.init(PopoverLayout.column(lines, spacing: 8), fill: NSColor.brimRed.withAlphaComponent(0.10), insets: NSEdgeInsets(uniform: 14))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// The newest requests in a table whose columns line up across rows, and the footer's badge and note.
private final class RecentRequestsCardView: CardView, ShownElement {
    let elementKey: String? = "focus-requests"

    init(_ viewModel: RecentRequestsViewModel) {
        let title = NSStackView(views: [
            NSTextField.label(viewModel.title, .headline), PopoverLayout.flexibleSpace(),
            NSTextField.label(viewModel.order, .caption1, color: .secondaryLabelColor),
        ])
        let header = viewModel.columns.map { NSTextField.label($0, .caption1, color: .secondaryLabelColor) }
        let rows = viewModel.rows.map { RequestRowView($0) }
        let divider = NSBox()
        divider.boxType = .separator
        var lines: [NSView] = [title, Self.row(header, accessible: false), divider] + rows
        if let footer = viewModel.footer {
            var views: [NSView] = [ExactnessBadgeView(footer.badge)]
            if let note = footer.note { views.append(NSTextField.label(note, .caption1, color: .secondaryLabelColor)) }
            let row = NSStackView(views: views)
            row.spacing = 6
            lines.append(row)
        }
        let column = PopoverLayout.column(lines, spacing: 6)
        column.setCustomSpacing(8, after: title)
        super.init(column, insets: NSEdgeInsets(uniform: 14))
        // Each column after the first is as wide as its widest cell, the first takes the rest.
        for index in 1..<header.count {
            let cells = [header[index]] + rows.map { $0.cells[index] }
            for cell in cells.dropFirst() {
                cell.widthAnchor.constraint(equalTo: cells[0].widthAnchor).isActive = true
            }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    static func row(_ cells: [NSView], accessible: Bool) -> NSStackView {
        let row = NSStackView(views: cells)
        row.spacing = 10
        row.alignment = .firstBaseline
        for (index, cell) in cells.enumerated() {
            cell.setContentHuggingPriority(index == 0 ? .init(1) : .defaultHigh, for: .horizontal)
            cell.setContentCompressionResistancePriority(.required, for: .horizontal)
            (cell as? NSTextField)?.alignment = index == 0 ? .natural : .right
            cell.setAccessibilityElement(accessible)
        }
        return row
    }
}

/// One request, read as one sentence; its counts' exactness is each cell's tooltip.
private final class RequestRowView: NSView, ShownElement {
    let elementKey: String?
    let cells: [NSView]

    init(_ viewModel: RecentRequestsViewModel.Row) {
        func cell(_ text: String, color: NSColor = .labelColor, weight: NSFont.Weight = .regular) -> NSTextField {
            let label = NSTextField.label(text, .callout, color: color)
            label.font = .monospacedDigits(.callout, weight: weight)
            label.toolTip = viewModel.toolTip
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
            return label
        }
        // The spinner and the duration are different elements, so the duration fades in as the spinner goes.
        let time: NSView = switch viewModel.time {
        case let .duration(text): Self.duration(text, key: "request-duration \(viewModel.number)", toolTip: viewModel.toolTip)
        case .responding: Self.spinner(key: "request-responding \(viewModel.number)")
        }
        cells = [
            cell(viewModel.number, weight: .semibold), cell(viewModel.input), cell(viewModel.cached, color: .secondaryLabelColor),
            cell(viewModel.output), time, Self.growth(viewModel.growth, cell: cell),
        ]
        elementKey = "request \(viewModel.number)"
        super.init(frame: .zero)
        addPinned(RecentRequestsCardView.row(cells, accessible: false))
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private static func duration(_ text: String, key: String, toolTip: String?) -> NSView {
        let label = RollingNumberLabel(text, style: .callout, color: .secondaryLabelColor, value: nil, key: key)
        label.font = .monospacedDigits(.callout)
        label.toolTip = toolTip
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        return label
    }

    /// Drawn at rest, without spinning.
    private static func spinner(key: String) -> NSView {
        let spinner = ElementSpinner()
        spinner.elementKey = key
        spinner.style = .spinning
        spinner.controlSize = .mini
        spinner.isIndeterminate = true
        spinner.isDisplayedWhenStopped = true
        return spinner
    }

    private static func growth(
        _ growth: RecentRequestsViewModel.Row.Growth, cell: (String, NSColor, NSFont.Weight) -> NSTextField
    ) -> NSView {
        switch growth {
        case let .setup(text, caption):
            let caption = NSTextField.label(caption, .caption1, color: .secondaryLabelColor)
            caption.alignment = .right
            let stack = NSStackView(views: [cell(text, .secondaryLabelColor, .regular), caption])
            stack.orientation = .vertical
            stack.alignment = .trailing
            stack.spacing = 0
            return stack
        case let .largest(text):
            return LargestGrowthView(label: cell(text, .brimAmber, .semibold))
        case let .plain(text):
            return cell(text, .labelColor, .regular)
        case let .unknown(text):
            return cell(text, .secondaryLabelColor, .regular)
        }
    }
}

private final class LargestGrowthView: RoundedBackgroundView {
    private let label: NSTextField

    init(label: NSTextField) {
        self.label = label
        super.init(frame: .zero)
        fillColor = NSColor.brimAmber.withAlphaComponent(0.18)
        cornerRadius = 5
        addPinned(label, insets: NSEdgeInsets(top: 2, left: 6, bottom: 2, right: 6))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var firstBaselineOffsetFromTop: CGFloat { 2 + label.firstBaselineOffsetFromTop }
}
