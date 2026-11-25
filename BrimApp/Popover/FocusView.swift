import BrimCore
import Cocoa

/// One session on its own: the session card, then the overflow or turns-left card, then the recent requests, 10 apart.
final class FocusView: NSStackView {
    var onAction: (SessionMenuItem.Action) -> Void = { _ in }
    private(set) var renameField: RenameField?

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
        orientation = .vertical
        alignment = .leading
        spacing = 10
        for view in views { view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true }
        card.onAction = { [weak self] in self?.onAction($0) }
        renameField = card.renameField
    }
}

enum FocusLayout {
    /// Stacks views top to bottom, each as wide as the column.
    static func column(_ views: [NSView], spacing: CGFloat) -> NSStackView {
        let stack = NSStackView(views: views)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = spacing
        for view in views { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        return stack
    }

    static func card(_ content: NSView, fill: NSColor = .quaternaryFill(0.5), padding: CGFloat) -> RoundedBackgroundView {
        let card = RoundedBackgroundView()
        card.fillColor = fill
        card.cornerRadius = 12
        card.addPinned(content, insets: NSEdgeInsets(top: padding, left: padding, bottom: padding, right: padding))
        return card
    }

    static func wrapping(_ text: NSAttributedString) -> NSTextField {
        let label = WrappingLabel(wrappingLabelWithString: "")
        label.attributedStringValue = text
        label.setContentHuggingPriority(.init(1), for: .horizontal)
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return label
    }

    static func wrapping(_ text: String, _ style: NSFont.TextStyle, color: NSColor = .labelColor) -> NSTextField {
        wrapping(NSAttributedString(string: text, attributes: [.font: NSFont.preferredFont(forTextStyle: style), .foregroundColor: color]))
    }

    static func flexibleSpace() -> NSView {
        let space = NSView()
        space.setContentHuggingPriority(.init(1), for: .horizontal)
        return space
    }
}

/// A label that wraps at the width it's given, so its height follows its lines.
private final class WrappingLabel: NSTextField {
    override func layout() {
        super.layout()
        if preferredMaxLayoutWidth != frame.width {
            preferredMaxLayoutWidth = frame.width
            invalidateIntrinsicContentSize()
        }
    }
}

/// About how many turns are left, read as one element.
private final class TurnsLeftCardView: RoundedBackgroundView {
    init(_ viewModel: TurnsLeftCardViewModel) {
        super.init(frame: .zero)
        fillColor = .quaternaryFill(0.5)
        cornerRadius = 12
        let clock = NSImageView(image: .symbol("clock.badge.questionmark", pointSize: 13, weight: .regular) ?? NSImage())
        clock.contentTintColor = .secondaryLabelColor
        let text = FocusLayout.wrapping(NSAttributedString(viewModel.text, font: .preferredFont(forTextStyle: .callout)))
        let row = NSStackView(views: [clock, text, ExactnessBadgeView(viewModel.badge)])
        row.spacing = 10
        addPinned(row, insets: NSEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
        toolTip = viewModel.toolTip
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// What ran out of context, on red.
private final class OverflowCardView: RoundedBackgroundView {
    init(_ viewModel: OverflowCardViewModel) {
        super.init(frame: .zero)
        fillColor = NSColor.brimRed.withAlphaComponent(0.10)
        cornerRadius = 12
        var lines: [NSView] = [NSTextField.label(viewModel.title, .headline)]
        if let needed = viewModel.needed {
            let line = FocusLayout.wrapping(NSAttributedString(needed.text, font: .preferredFont(forTextStyle: .callout)))
            line.toolTip = needed.toolTip
            line.setAccessibilityLabel(needed.accessibilityLabel)
            lines.append(line)
            if let over = needed.over {
                let label = NSTextField.label(over, .callout, color: .brimRed)
                label.font = .systemFont(ofSize: NSFont.preferredFont(forTextStyle: .callout).pointSize, weight: .semibold)
                lines.append(label)
            }
        }
        if let unknown = viewModel.unknownNeeded {
            lines.append(FocusLayout.wrapping(unknown, .callout, color: .secondaryLabelColor))
        }
        lines.append(StripedBarView(height: 10, cornerRadius: 3))
        if let advice = viewModel.advice {
            lines.append(FocusLayout.wrapping(advice.text, .callout))
            lines.append(FocusLayout.column(advice.tips.map { FocusLayout.wrapping($0, .callout, color: .secondaryLabelColor) }, spacing: 3))
        }
        addPinned(FocusLayout.column(lines, spacing: 8), insets: NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// The newest requests in a table whose columns line up across rows, and the footer's badge and note.
private final class RecentRequestsCardView: RoundedBackgroundView {
    init(_ viewModel: RecentRequestsViewModel) {
        super.init(frame: .zero)
        fillColor = .quaternaryFill(0.5)
        cornerRadius = 12
        let title = NSStackView(views: [
            NSTextField.label(viewModel.title, .headline), FocusLayout.flexibleSpace(),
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
        let column = FocusLayout.column(lines, spacing: 6)
        column.setCustomSpacing(8, after: title)
        addPinned(column, insets: NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))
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

    /// The first cell leading and stretching, the others trailing at their widest.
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
private final class RequestRowView: NSView {
    let cells: [NSView]

    init(_ viewModel: RecentRequestsViewModel.Row) {
        func cell(_ text: String, color: NSColor = .labelColor, weight: NSFont.Weight = .regular) -> NSTextField {
            let label = NSTextField.label(text, .callout, color: color)
            label.font = .monospacedDigits(.callout, weight: weight)
            label.toolTip = viewModel.toolTip
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
            return label
        }
        let time: NSView = switch viewModel.time {
        case let .duration(text): cell(text, color: .secondaryLabelColor)
        case .responding: Self.spinner()
        }
        cells = [
            cell(viewModel.number, weight: .semibold), cell(viewModel.input), cell(viewModel.cached, color: .secondaryLabelColor),
            cell(viewModel.output), time, Self.growth(viewModel.growth, cell: cell),
        ]
        super.init(frame: .zero)
        addPinned(RecentRequestsCardView.row(cells, accessible: false))
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Shown at rest, as motion waits for its own slice.
    private static func spinner() -> NSView {
        let spinner = NSProgressIndicator()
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

/// The largest growth on amber, its text on the row's baseline.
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
