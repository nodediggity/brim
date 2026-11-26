import BrimCore
import Cocoa

/// The overview's tiles over the grouped list, or the Ended screen's list alone. A row's click and its context menu's
/// items name its session.
final class SessionListView: NSStackView {
    var onSelect: (Session.Key) -> Void = { _ in }
    var onAction: (SessionMenuItem.Action, Session.Key) -> Void = { _, _ in }
    var onFilter: (SessionFilter?) -> Void = { _ in }

    convenience init(tiles: [SummaryTileViewModel], groups: [SimulatorGroupViewModel]) {
        let tileViews = tiles.map { SummaryTileView($0) }
        var views: [NSView] = tiles.isEmpty ? [] : [SummaryTilesView(tileViews)]
        var rows: [SessionListRowView] = []
        for group in groups {
            views.append(SimulatorHeaderView(group))
            for app in group.apps {
                let card = AppCardView(app)
                rows += card.rows
                views.append(card)
            }
        }
        self.init(views: views)
        orientation = .vertical
        alignment = .leading
        spacing = 10
        for view in views { view.widthAnchor.constraint(equalTo: widthAnchor).isActive = true }
        for row in rows {
            let key = row.key
            row.onPress = { [weak self] in self?.onSelect(key) }
            row.onAction = { [weak self] in self?.onAction($0, key) }
        }
        for tile in tileViews {
            tile.onFilter = { [weak self] in self?.onFilter($0) }
        }
    }
}

/// Three equal tiles in a row.
private final class SummaryTilesView: NSStackView {
    convenience init(_ tiles: [SummaryTileView]) {
        self.init(views: tiles)
        distribution = .fillEqually
        spacing = 8
    }
}

/// A count over its caption, red on red when it's an alert; one accessibility element. When enabled it's a button that
/// chooses its filter, outlined while that filter is in use.
final class SummaryTileView: PressableRow {
    var onFilter: (SessionFilter?) -> Void = { _ in }
    let isOutlined: Bool
    private let outlineColor: NSColor

    init(_ viewModel: SummaryTileViewModel) {
        isOutlined = viewModel.isChosen
        outlineColor = viewModel.isAlert ? .brimRed : .secondaryLabelColor
        super.init()
        restingColor = viewModel.isAlert ? NSColor.brimRed.withAlphaComponent(0.15) : .secondaryFill(0.12)
        if viewModel.isEnabled {
            hoverColor = viewModel.isAlert ? NSColor.brimRed.withAlphaComponent(0.22) : .secondaryFill(0.2)
            let selects = viewModel.selects
            onPress = { [weak self] in self?.onFilter(selects) }
        }
        cornerRadius = 10
        let number = NSTextField.label(viewModel.number, .title2, color: viewModel.isAlert ? .brimRed : .labelColor)
        number.font = .monospacedDigits(.title2, weight: .bold)
        let caption = NSTextField.label(viewModel.caption, .caption1, color: .secondaryLabelColor)
        caption.lineBreakMode = .byTruncatingTail
        caption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let column = NSStackView(views: [number, caption])
        column.orientation = .vertical
        column.alignment = .leading
        column.spacing = 2
        addPinned(column, insets: NSEdgeInsets(top: 10, left: 10, bottom: 10, right: 10))
        setAccessibilityRole(viewModel.isEnabled ? .button : .staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
        setAccessibilityHelp(viewModel.accessibilityHint)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isOutlined else { return }
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), xRadius: cornerRadius - 0.75, yRadius: cornerRadius - 0.75)
        outline.lineWidth = 1.5
        outlineColor.setStroke()
        outline.stroke()
    }
}

/// A phone or the Mac, the upper-cased title and the shut-down state, then each runtime note in amber.
private final class SimulatorHeaderView: NSStackView {
    convenience init(_ viewModel: SimulatorGroupViewModel) {
        let icon = NSImageView(image: .symbol(viewModel.isHost ? "desktopcomputer" : "iphone", pointSize: 10, weight: .semibold) ?? NSImage())
        icon.contentTintColor = .secondaryLabelColor
        icon.setAccessibilityElement(false)
        let font = NSFont.systemFont(ofSize: NSFont.preferredFont(forTextStyle: .caption1).pointSize, weight: .semibold)
        let title = NSTextField.label(viewModel.title, .caption1, color: .secondaryLabelColor)
        title.font = font
        var titleViews: [NSView] = [icon, title]
        if let state = viewModel.state {
            let label = NSTextField.label(state, .caption1, color: .tertiaryLabelColor)
            label.font = font
            titleViews.append(label)
        }
        let titleRow = NSStackView(views: titleViews)
        titleRow.spacing = 6
        titleRow.toolTip = viewModel.toolTip
        let notes = viewModel.notes.map { note -> NSView in
            let triangle = NSImageView(image: .symbol("exclamationmark.triangle", pointSize: 9, weight: .regular) ?? NSImage())
            triangle.contentTintColor = .brimAmber
            let text = FocusLayout.wrapping(note, .caption2, color: .brimAmber)
            let row = NSStackView(views: [triangle, text])
            row.alignment = .firstBaseline
            row.spacing = 4
            return row
        }
        self.init(views: [titleRow] + notes)
        orientation = .vertical
        alignment = .leading
        spacing = 2
        edgeInsets = NSEdgeInsets(top: 4, left: 0, bottom: 0, right: 0)
        for note in notes { note.widthAnchor.constraint(equalTo: widthAnchor).isActive = true }
    }
}

/// An app's avatar and name over its sessions' rows.
private final class AppCardView: RoundedBackgroundView {
    let rows: [SessionListRowView]

    init(_ viewModel: AppCardViewModel) {
        rows = viewModel.sessions.map { SessionListRowView($0) }
        super.init(frame: .zero)
        fillColor = .quaternaryFill(0.5)
        cornerRadius = 12
        let header = NSStackView(views: [AvatarView(viewModel.avatar, size: 22), NSTextField.label(viewModel.appName, .headline)])
        header.spacing = 8
        header.edgeInsets = NSEdgeInsets(top: 4, left: 6, bottom: 0, right: 6)
        addPinned(FocusLayout.column([header] + rows, spacing: 4), insets: NSEdgeInsets(top: 6, left: 6, bottom: 6, right: 6))
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

/// A session: its title and level glyph, its bar, its caption and status. A click shows it; its context menu renames it.
final class SessionListRowView: PressableRow {
    let key: Session.Key
    var onAction: (SessionMenuItem.Action) -> Void = { _ in }
    private let items: [SessionMenuItem]

    init(_ viewModel: SessionListRowViewModel) {
        key = viewModel.key
        items = viewModel.menu
        super.init()
        cornerRadius = 9
        restingColor = viewModel.isHighlighted ? .secondaryFill(0.18) : .clear
        hoverColor = .secondaryFill(viewModel.isHighlighted ? 0.24 : 0.12)

        let title = NSTextField.label(viewModel.title, .body)
        title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let glyph = NSImageView(image: MenuBarGlyphImage.make(viewModel.glyph))
        // A template glyph takes the label colour, as in the menu bar.
        glyph.contentTintColor = .labelColor
        glyph.setContentCompressionResistancePriority(.required, for: .horizontal)
        let top = NSStackView(views: [title, FocusLayout.flexibleSpace(), glyph])
        let caption = NSTextField.label(viewModel.caption, .caption1, color: .secondaryLabelColor)
        caption.font = .monospacedDigits(.caption1)
        caption.toolTip = viewModel.captionToolTip
        caption.lineBreakMode = .byTruncatingTail
        caption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        let bottom = NSStackView(views: [caption, FocusLayout.flexibleSpace(), Self.status(viewModel.status)])
        let bar: NSView = switch viewModel.bar {
        case let .fill(fill): ContextBarView(fill: fill, color: .bar(viewModel.level))
        case .stripes: StripedBarView(height: 6, cornerRadius: 3)
        }
        let column = FocusLayout.column([top, bar, bottom], spacing: 6)
        addPinned(column, insets: NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10))

        setAccessibilityLabel(viewModel.accessibilityLabel)
        setAccessibilityHelp(viewModel.accessibilityHint)
        menu = sessionMenu()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The row's context menu: the session's actions.
    private func sessionMenu() -> NSMenu {
        let menu = NSMenu()
        for item in items {
            menu.addItem(ClosureMenuItem(title: item.title) { [weak self] in self?.onAction(item.action) })
        }
        return menu
    }

    private static func status(_ status: SessionListRowViewModel.Status) -> NSView {
        switch status {
        case let .responding(text):
            let dot = NSImageView(image: .symbol("circle.fill", pointSize: 6, weight: .regular) ?? NSImage())
            dot.contentTintColor = .brimBlue
            let row = NSStackView(views: [dot, NSTextField.label(text, .caption1, color: .secondaryLabelColor)])
            row.spacing = 4
            return row
        case let .text(text):
            return NSTextField.label(text, .caption1, color: .secondaryLabelColor)
        }
    }
}

/// A 6-high capsule: the track, then the fill in its colour, clamped to the bar.
private final class ContextBarView: NSView {
    private let fill: Double
    private let color: NSColor

    init(fill: Double, color: NSColor) {
        self.fill = fill
        self.color = color
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 6) }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        NSColor.quaternaryFill(1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        let width = bounds.width * min(max(fill, 0), 1)
        guard width > 0 else { return }
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: max(width, bounds.height), height: bounds.height), xRadius: radius, yRadius: radius).fill()
    }
}
