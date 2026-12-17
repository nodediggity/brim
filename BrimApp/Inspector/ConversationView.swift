import BrimCore
import Cocoa

/// The conversation card: what fills the context, in order, then the total.
final class ConversationView: NSView {
    private let card = InspectorCardView()

    init() {
        super.init(frame: .zero)
        addPinned(card)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: ConversationViewModel) {
        let header = NSStackView.inspectorHeader(title: viewModel.title, trailing: Self.key(viewModel.key))
        let rows = NSStackView(views: viewModel.rows.map { Self.row($0, longTag: viewModel.longTag) })
        rows.orientation = .vertical
        rows.alignment = .leading
        rows.spacing = 7
        for row in rows.arrangedSubviews { row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true }
        let divider = NSBox()
        divider.boxType = .separator
        var content: [NSView] = [header, rows, divider, Self.total(viewModel.total)]
        if let caption = viewModel.caption {
            let label = NSTextField(wrappingLabelWithString: caption)
            label.font = .preferredFont(forTextStyle: .caption1)
            label.textColor = .secondaryLabelColor
            content.append(label)
        }
        card.setRows(content)
        card.stack.setCustomSpacing(4 + 7, after: rows)
        card.stack.setCustomSpacing(4 + 7, after: divider)
        card.stack.setCustomSpacing(7, after: content[3])
    }

    private static func key(_ entries: [ConversationViewModel.KeyEntry]) -> NSView {
        let key = NSStackView(
            views: entries.map { entry in
                let item = NSStackView(views: [
                    ExactnessMarkView(entry.exactness), NSTextField.label(entry.title, .caption1, color: .secondaryLabelColor),
                ])
                item.spacing = 3
                item.alignment = .centerY
                return item
            })
        key.spacing = 10
        return key
    }

    private static func row(_ row: ConversationViewModel.Row, longTag: String) -> NSView {
        let color: NSColor = row.isFailure ? .brimRed : .labelColor
        let swatch: NSView =
            switch row.swatch {
            case .part(let part): LegendSwatchView(.fill(.part(part)))
            case .warning: Self.warningIcon()
            }
        let title = NSTextField.label(row.title, .callout, color: color)
        var views: [NSView] = [swatch, title]
        if row.isLong { views.append(Self.tag(longTag)) }
        let value = NSTextField.label(row.value, .callout, color: row.isLong ? .brimAmber : color)
        value.font = .monospacedDigits(.callout, weight: row.isLong ? .semibold : .regular)
        value.setContentCompressionResistancePriority(.required, for: .horizontal)
        views += [PopoverLayout.flexibleSpace(), value]
        if let mark = row.mark { views.append(ExactnessMarkView(mark.exactness, toolTip: mark.toolTip)) }
        let view = InspectorRowView(views, accessibilityLabel: row.accessibilityLabel)
        view.elementKey = "conversation \(row.title)"
        return view
    }

    private static func total(_ total: ConversationViewModel.Total) -> NSView {
        let title = NSTextField.label(total.title, .headline)
        let value = RollingNumberLabel(total.value, style: .headline, value: total.tokens.map(Double.init), key: "conversation-total")
        value.font = .monospacedDigits(.headline, weight: .bold)
        value.setContentCompressionResistancePriority(.required, for: .horizontal)
        let mark = ExactnessMarkView(total.mark.exactness, toolTip: total.mark.toolTip)
        let row = InspectorRowView([title, PopoverLayout.flexibleSpace(), value, mark], accessibilityLabel: total.accessibilityLabel)
        row.edgeInsets = NSEdgeInsets(top: 0, left: 20, bottom: 0, right: 0)
        return row
    }

    private static func warningIcon() -> NSView {
        let icon = NSImageView(image: .symbol("exclamationmark.triangle.fill", pointSize: 11, weight: .regular) ?? NSImage())
        icon.contentTintColor = .brimRed
        icon.widthAnchor.constraint(equalToConstant: 10).isActive = true
        return icon
    }

    private static func tag(_ text: String) -> NSView {
        let pill = RoundedBackgroundView()
        pill.fillColor = .scaled(.brimAmber, 0.18)
        pill.cornerRadius = 4
        let label = NSTextField.label(text, .caption1, color: .brimAmber)
        label.font = .textStyle(.caption1, weight: .semibold)
        label.setContentCompressionResistancePriority(.required, for: .horizontal)
        pill.addPinned(label, insets: NSEdgeInsets(top: 1, left: 5, bottom: 1, right: 5))
        return pill
    }
}
