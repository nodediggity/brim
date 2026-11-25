import BrimCore
import Cocoa

/// The focus layout's first card: the header, the big number with the counts, the context bar and the legend.
final class SessionCardView: RoundedBackgroundView {
    var onAction: (SessionMenuItem.Action) -> Void = { _ in }
    /// Replaces the title while the session is being renamed.
    let renameField: RenameField?

    init(_ viewModel: SessionCardViewModel) {
        let header = SessionHeaderView(viewModel.header)
        renameField = header.renameField
        super.init(frame: .zero)
        fillColor = .quaternaryFill(0.5)
        cornerRadius = 12
        header.onAction = { [weak self] in self?.onAction($0) }
        let parts: [NSView] = [
            header,
            FillView(viewModel.fill),
            SegmentedContextBarView(viewModel.bar),
        ] + (viewModel.legend.map { [PartsLegendView($0)] } ?? [])
        addPinned(FocusLayout.column(parts, spacing: 12), insets: NSEdgeInsets(top: 14, left: 14, bottom: 14, right: 14))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// Avatar, app name and session title, or the rename field, device, status and the actions menu.
private final class SessionHeaderView: NSStackView {
    var onAction: (SessionMenuItem.Action) -> Void = { _ in }
    private(set) var renameField: RenameField?

    convenience init(_ viewModel: SessionHeaderViewModel) {
        let appName = NSTextField.label(viewModel.appName, .headline)
        appName.setContentCompressionResistancePriority(.init(760), for: .horizontal)
        let title: NSView
        var renameField: RenameField?
        var sessionTitle: SessionTitleLabel?
        if viewModel.isRenaming {
            let field = RenameField(text: viewModel.name, placeholder: viewModel.namePlaceholder)
            renameField = field
            title = field
        } else {
            let label = SessionTitleLabel(viewModel.title, toolTip: viewModel.titleToolTip)
            sessionTitle = label
            title = label
        }
        let names = NSStackView(views: [appName, title])
        names.spacing = 6
        names.alignment = .firstBaseline
        let device = NSTextField.label(viewModel.deviceLine, .caption1, color: .secondaryLabelColor)
        let text = FocusLayout.column([names, device], spacing: 2)
        let space = NSView()
        space.setContentHuggingPriority(.init(1), for: .horizontal)
        space.widthAnchor.constraint(greaterThanOrEqualToConstant: 4).isActive = true
        var forward: (SessionMenuItem.Action) -> Void = { _ in }
        let actions = SessionActionsButton(viewModel) { forward($0) }
        let status = StatusView(viewModel.status)
        status.setContentCompressionResistancePriority(.required, for: .horizontal)
        self.init(views: [AvatarView(viewModel.avatar, size: 34), text, space, status, actions])
        spacing = 10
        alignment = .centerY
        self.renameField = renameField
        forward = { [weak self] in self?.onAction($0) }
        sessionTitle?.onDoubleClick = { [weak self] in self?.onAction(.rename) }
    }
}

/// The session's title, one line, secondary; a double-click starts renaming.
final class SessionTitleLabel: NSTextField {
    var onDoubleClick: () -> Void = {}

    convenience init(_ title: String, toolTip: String) {
        self.init(labelWithString: title)
        font = .preferredFont(forTextStyle: .callout)
        textColor = .secondaryLabelColor
        lineBreakMode = .byTruncatingTail
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        self.toolTip = toolTip
    }

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2 {
            onDoubleClick()
        } else {
            super.mouseDown(with: event)
        }
    }
}

/// The title's place while renaming: Return commits the name, Escape cancels, and each edit is reported so it can be
/// kept while the popover is redrawn.
final class RenameField: NSTextField, NSTextFieldDelegate {
    var onCommit: (String) -> Void = { _ in }
    var onCancel: () -> Void = {}
    /// The text and the selection after each edit.
    var onEdit: (String, NSRange) -> Void = { _, _ in }

    convenience init(text: String, placeholder: String) {
        self.init(string: text)
        placeholderString = placeholder
        bezelStyle = .roundedBezel
        font = .preferredFont(forTextStyle: .callout)
        lineBreakMode = .byTruncatingTail
        cell?.isScrollable = true
        setContentHuggingPriority(.init(1), for: .horizontal)
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setAccessibilityLabel(placeholder)
        delegate = self
        // As wide as the header leaves room for, above the views that only hug and below those that resist, and at least
        // wide enough to edit in, the app name beside it giving way first.
        let wide = widthAnchor.constraint(equalToConstant: 10_000)
        wide.priority = .init(300)
        let editable = widthAnchor.constraint(greaterThanOrEqualToConstant: 120)
        editable.priority = .init(770)
        NSLayoutConstraint.activate([wide, editable])
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            onCommit(stringValue)
            return true
        case #selector(NSResponder.cancelOperation(_:)):
            onCancel()
            return true
        default:
            return false
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        onEdit(stringValue, currentEditor()?.selectedRange ?? NSRange(location: stringValue.utf16.count, length: 0))
    }
}

/// The `⋯` button that pops up the session's actions.
final class SessionActionsButton: ActionButton {
    private var items: [SessionMenuItem] = []
    private var onAction: (SessionMenuItem.Action) -> Void = { _ in }

    convenience init(_ viewModel: SessionHeaderViewModel, onAction: @escaping (SessionMenuItem.Action) -> Void) {
        self.init(frame: .zero)
        items = viewModel.actions
        self.onAction = onAction
        isBordered = false
        image = .symbol("ellipsis.circle", pointSize: 15, weight: .regular)
        contentTintColor = .secondaryLabelColor
        setAccessibilityLabel(viewModel.actionsAccessibilityLabel)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        onPress = { [weak self] in
            guard let self else { return }
            actionsMenu().popUp(positioning: nil, at: NSPoint(x: 0, y: bounds.maxY + 4), in: self)
        }
    }

    func actionsMenu() -> NSMenu {
        let menu = NSMenu()
        for item in items {
            menu.addItem(ClosureMenuItem(title: item.title) { [onAction] in onAction(item.action) })
        }
        return menu
    }
}

/// `Responding` as a blue pill, or the status as secondary text.
private final class StatusView: NSView {
    init(_ status: SessionHeaderViewModel.Status) {
        super.init(frame: .zero)
        switch status {
        case let .responding(text):
            let pill = RoundedBackgroundView()
            pill.fillColor = NSColor.brimBlue.withAlphaComponent(0.15)
            let dots = NSImageView(image: .symbol("ellipsis", pointSize: 10, weight: .semibold) ?? NSImage())
            dots.contentTintColor = .brimBlue
            dots.setAccessibilityElement(false)
            dots.setContentCompressionResistancePriority(.required, for: .horizontal)
            let label = NSTextField.label(text, .caption1, color: .brimBlue)
            label.font = .monospacedDigits(.caption1, weight: .semibold)
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
            let row = NSStackView(views: [dots, label])
            row.spacing = 5
            pill.addPinned(row, insets: NSEdgeInsets(top: 3, left: 8, bottom: 3, right: 8))
            addPinned(pill)
            pill.postsFrameChangedNotifications = true
            capsule = pill
        case let .text(text):
            let label = NSTextField.label(text, .caption1, color: .secondaryLabelColor)
            label.setContentCompressionResistancePriority(.required, for: .horizontal)
            addPinned(label)
        }
    }

    private weak var capsule: RoundedBackgroundView?

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        capsule?.cornerRadius = (capsule?.bounds.height ?? 0) / 2
    }
}

/// The big number at the left and the counts at the right, read as one element.
private final class FillView: NSView {
    init(_ viewModel: FillViewModel) {
        super.init(frame: .zero)
        let color = NSColor.number(viewModel.level)
        let amount: NSView
        switch viewModel.amount {
        case let .percent(number):
            let text = NSMutableAttributedString(
                string: number, attributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 44, weight: .bold), .foregroundColor: color])
            text.append(NSAttributedString(string: "%", attributes: [.font: NSFont.systemFont(ofSize: 20, weight: .bold), .foregroundColor: color]))
            amount = NSTextField(labelWithAttributedString: text)
        case let .unknown(text):
            let label = NSTextField(labelWithString: text)
            label.font = .monospacedDigitSystemFont(ofSize: 44, weight: .bold)
            label.textColor = color
            amount = label
        case let .full(text):
            let triangle = NSImageView(image: .symbol("exclamationmark.triangle.fill", pointSize: 30, weight: .bold) ?? NSImage())
            triangle.contentTintColor = color
            let label = NSTextField(labelWithString: text)
            label.font = .systemFont(ofSize: 34, weight: .bold)
            label.textColor = color
            let row = NSStackView(views: [triangle, label])
            row.spacing = 6
            amount = row
        }
        amount.setContentCompressionResistancePriority(.required, for: .horizontal)

        let counts = NSMutableAttributedString(
            string: viewModel.counts, attributes: [.font: NSFont.monospacedDigits(.callout), .foregroundColor: NSColor.secondaryLabelColor])
        let emphasis = (viewModel.counts as NSString).range(of: viewModel.countsEmphasis)
        if emphasis.location != NSNotFound {
            counts.addAttribute(.font, value: NSFont.monospacedDigits(.callout, weight: .semibold), range: emphasis)
        }
        let countsLabel = NSTextField(labelWithAttributedString: counts)
        countsLabel.maximumNumberOfLines = 1
        countsLabel.lineBreakMode = .byTruncatingHead
        countsLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let badge = ExactnessBadgeView(viewModel.badge)
        let left = viewModel.tokensLeft.map { left in
            let label = NSTextField.label(left.text, .callout, color: .secondaryLabelColor)
            label.font = .monospacedDigits(.callout)
            label.toolTip = left.toolTip
            return label
        }
        // The number at the leading edge; the counts and their badge, then the tokens left, at the trailing edge a
        // little lower, giving way to the number from their start.
        for view in [amount, countsLabel, badge] + (left.map { [$0] } ?? []) {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            amount.leadingAnchor.constraint(equalTo: leadingAnchor),
            amount.topAnchor.constraint(equalTo: topAnchor),
            amount.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            badge.trailingAnchor.constraint(equalTo: trailingAnchor),
            badge.centerYAnchor.constraint(equalTo: countsLabel.centerYAnchor),
            countsLabel.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            countsLabel.trailingAnchor.constraint(equalTo: badge.leadingAnchor, constant: -6),
            countsLabel.leadingAnchor.constraint(greaterThanOrEqualTo: amount.trailingAnchor, constant: 8),
            countsLabel.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
        ])
        if let left {
            NSLayoutConstraint.activate([
                left.topAnchor.constraint(equalTo: countsLabel.bottomAnchor, constant: 4),
                left.trailingAnchor.constraint(equalTo: trailingAnchor),
                left.leadingAnchor.constraint(greaterThanOrEqualTo: amount.trailingAnchor, constant: 8),
                left.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            ])
        }
        let hug = heightAnchor.constraint(equalToConstant: 0)
        hug.priority = .defaultLow
        hug.isActive = true

        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// The parts in two columns, each a colour square, its label and its count; the counting note under them.
private final class PartsLegendView: NSStackView {
    convenience init(_ viewModel: PartsLegendViewModel) {
        let entries = viewModel.entries.map { LegendEntryView($0) }
        let grid = NSGridView(numberOfColumns: 2, rows: 0)
        grid.columnSpacing = 16
        grid.rowSpacing = 6
        for pair in stride(from: 0, to: entries.count, by: 2) {
            grid.addRow(with: [entries[pair], pair + 1 < entries.count ? entries[pair + 1] : NSGridCell.emptyContentView])
        }
        grid.column(at: 0).xPlacement = .fill
        grid.column(at: 1).xPlacement = .fill
        var views: [NSView] = [grid]
        if let note = viewModel.note {
            let circle = NSImageView(image: .symbol("circle", pointSize: 9, weight: .regular) ?? NSImage())
            circle.contentTintColor = .secondaryLabelColor
            circle.setAccessibilityElement(false)
            let row = NSStackView(views: [circle, NSTextField.label(note, .caption1, color: .secondaryLabelColor)])
            row.spacing = 5
            views.append(row)
        }
        self.init(views: views)
        orientation = .vertical
        alignment = .leading
        spacing = 8
        grid.widthAnchor.constraint(equalTo: widthAnchor).isActive = true
        entries.first.map { first in entries.dropFirst().forEach { $0.widthAnchor.constraint(equalTo: first.widthAnchor).isActive = true } }
    }
}

private final class LegendEntryView: NSStackView {
    convenience init(_ entry: PartsLegendViewModel.Entry) {
        let isFree = entry.part == .free
        let label = NSTextField.label(entry.label, .subheadline, color: isFree ? .secondaryLabelColor : .labelColor)
        let count = NSTextField.label(entry.tokens.text, .subheadline, color: isFree ? .secondaryLabelColor : .labelColor)
        count.font = .monospacedDigits(.subheadline)
        count.setContentCompressionResistancePriority(.required, for: .horizontal)
        count.toolTip = entry.tokens.toolTip
        let space = NSView()
        space.setContentHuggingPriority(.init(1), for: .horizontal)
        self.init(views: [PartSquare(part: entry.part), label, space, count])
        spacing = 6
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(entry.tokens.accessibilityLabel)
    }
}

/// A 9 square in the part's colour; outlined for the free space.
private final class PartSquare: NSView {
    private let part: SessionInsights.Part

    init(part: SessionInsights.Part) {
        self.part = part
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: 9, height: 9) }

    override func draw(_ dirtyRect: NSRect) {
        if part == .free {
            let square = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 2, yRadius: 2)
            square.lineWidth = 1
            NSColor.secondaryLabelColor.setStroke()
            square.stroke()
        } else {
            NSColor.part(part).setFill()
            NSBezierPath(roundedRect: bounds, xRadius: 2, yRadius: 2).fill()
        }
    }
}
