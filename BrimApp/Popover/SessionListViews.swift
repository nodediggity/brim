import BrimCore
import Cocoa

final class SessionListView: NSStackView {
    var onSelect: (Session.Key) -> Void = { _ in }
    var onAction: (SessionMenuItem.Action, Session.Key) -> Void = { _, _ in }
    var onFilter: (SessionFilter?) -> Void = { _ in }
    var onRelaunch: (AppRelaunchTarget) -> Void = { _ in }
    var onDismissRelaunch: (ProcessID) -> Void = { _ in }

    convenience init(tiles: [SummaryTileViewModel], groups: [SimulatorGroupViewModel]) {
        let tileViews = tiles.enumerated().map { SummaryTileView($1, index: $0) }
        let tileRow = NSStackView(views: tileViews)
        tileRow.distribution = .fillEqually
        tileRow.spacing = 8
        var views: [NSView] = tiles.isEmpty ? [] : [tileRow]
        var rows: [SessionListRowView] = []
        var cards: [AppCardView] = []
        for group in groups {
            views.append(SimulatorHeaderView(group))
            for app in group.apps {
                let card = AppCardView(app)
                rows += card.rows
                cards.append(card)
                views.append(card)
            }
        }
        self.init(views: views)
        arrangeAsColumn(spacing: 10)
        for row in rows {
            let key = row.key
            row.onPress = { [weak self] in self?.onSelect(key) }
            row.onAction = { [weak self] in self?.onAction($0, key) }
        }
        for tile in tileViews {
            tile.onFilter = { [weak self] in self?.onFilter($0) }
        }
        for card in cards {
            card.onRelaunch = { [weak self] in self?.onRelaunch($0) }
            card.onDismissRelaunch = { [weak self] in self?.onDismissRelaunch($0) }
        }
    }
}

final class SummaryTileView: PressableRow {
    var onFilter: (SessionFilter?) -> Void = { _ in }
    let isOutlined: Bool
    private let outlineColor: NSColor
    private let filters: Bool

    /// `index` keeps its number the same element as its count changes.
    init(_ viewModel: SummaryTileViewModel, index: Int) {
        isOutlined = viewModel.isChosen
        outlineColor = viewModel.isAlert ? .brimRed : .secondaryLabelColor
        filters = viewModel.isEnabled
        super.init()
        restingColor = viewModel.isAlert ? NSColor.brimRed.withAlphaComponent(0.15) : .secondaryFill(0.12)
        if viewModel.isEnabled {
            hoverColor = viewModel.isAlert ? NSColor.brimRed.withAlphaComponent(0.22) : .secondaryFill(0.2)
            let selects = viewModel.selects
            onPress = { [weak self] in self?.onFilter(selects) }
        }
        cornerRadius = 10
        setAccessibilityIdentifier("tile \(index)")
        let number = RollingNumberLabel(
            viewModel.number, style: .title2, color: viewModel.isAlert ? .brimRed : .labelColor, value: Double(viewModel.count),
            key: "tile-number \(index)")
        number.font = .monospacedDigits(.title2, weight: .bold)
        let caption = NSTextField.label(viewModel.caption, .caption1, color: .secondaryLabelColor)
        addPinned(PopoverLayout.column([number, caption], spacing: 2), insets: NSEdgeInsets(uniform: 10))
        setAccessibilityRole(viewModel.isEnabled ? .button : .staticText)
        setAccessibilityLabel(viewModel.accessibilityLabel)
        setAccessibilityHelp(viewModel.accessibilityHint)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// A tile that doesn't filter is text, which the keyboard passes by.
    override var acceptsFirstResponder: Bool { filters && super.acceptsFirstResponder }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isOutlined else { return }
        let outline = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.75, dy: 0.75), xRadius: cornerRadius - 0.75, yRadius: cornerRadius - 0.75)
        outline.lineWidth = 1.5
        outlineColor.setStroke()
        outline.stroke()
    }
}

private final class SimulatorHeaderView: NSStackView, ShownElement {
    private(set) var elementKey: String?

    convenience init(_ viewModel: SimulatorGroupViewModel) {
        let icon = NSImageView(image: .symbol(viewModel.isHost ? "desktopcomputer" : "iphone", pointSize: 10, weight: .semibold) ?? NSImage())
        icon.contentTintColor = .secondaryLabelColor
        icon.hideFromAccessibility()
        let font = NSFont.textStyle(.caption1, weight: .semibold)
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
        title.setAccessibilityHelp(viewModel.toolTip)
        let notes = viewModel.notes.map { note -> NSView in
            let triangle = NSImageView(image: .symbol("exclamationmark.triangle", pointSize: 9, weight: .regular) ?? NSImage())
            triangle.contentTintColor = .brimAmber
            triangle.hideFromAccessibility()
            let text = PopoverLayout.wrapping(note, .caption2, color: .brimAmber)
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
        elementKey = "simulator \(viewModel.id)"
        for note in notes { note.widthAnchor.constraint(equalTo: widthAnchor).isActive = true }
    }
}

private final class AppCardView: CardView {
    let rows: [SessionListRowView]
    var onRelaunch: (AppRelaunchTarget) -> Void = { _ in }
    var onDismissRelaunch: (ProcessID) -> Void = { _ in }

    init(_ viewModel: AppCardViewModel) {
        rows = viewModel.sessions.map { SessionListRowView($0) }
        let relaunch = viewModel.relaunch
        let control: NSView =
            relaunch.state == .running
            ? RelaunchSpinner(relaunch.accessibilityLabel, key: "relaunch-running \(viewModel.id)")
            : RelaunchButton(relaunch, key: "relaunch \(viewModel.id)")
        let header = NSStackView(views: [
            AvatarView(viewModel.avatar, size: 22), NSTextField.label(viewModel.appName, .headline), PopoverLayout.flexibleSpace(), control,
        ])
        header.spacing = 8
        header.edgeInsets = NSEdgeInsets(top: 4, left: 6, bottom: 0, right: 6)
        let failure = relaunch.failure.map {
            RelaunchFailureLine(message: $0, dismissTitle: relaunch.dismissTitle, key: "relaunch-failure \(viewModel.id)")
        }
        super.init(PopoverLayout.column([header] + (failure.map { [$0] } ?? []) + rows, spacing: 4), insets: NSEdgeInsets(uniform: 6))
        elementKey = "app \(viewModel.id)"
        (control as? RelaunchButton)?.onPress = { [weak self] in self?.onRelaunch(relaunch.target) }
        failure?.onDismiss = { [weak self] in self?.onDismissRelaunch(relaunch.target.process) }
    }
}

/// A mini spinner in the relaunch button's place, spinning only while in a window so snapshots draw it at rest.
private final class RelaunchSpinner: NSProgressIndicator, ShownElement {
    private(set) var elementKey: String?
    let entrance = ElementEntrance.fade(.layout)

    convenience init(_ accessibilityLabel: String, key: String) {
        self.init(frame: .zero)
        elementKey = key
        style = .spinning
        controlSize = .mini
        isIndeterminate = true
        isDisplayedWhenStopped = true
        setAccessibilityLabel(accessibilityLabel)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil { stopAnimation(nil) } else { startAnimation(nil) }
    }
}

/// An app's Relaunch with Probe button, its symbol alone, dimmed and disabled when it can't run.
final class RelaunchButton: ActionButton, ShownElement {
    private(set) var elementKey: String?
    let entrance = ElementEntrance.fade(.layout)

    convenience init(_ viewModel: AppRelaunchViewModel, key: String) {
        self.init(frame: .zero)
        elementKey = key
        isBordered = false
        image = .symbol("arrow.clockwise.circle", pointSize: 13, weight: .regular)
        isEnabled = viewModel.state == .available
        contentTintColor = isEnabled ? .secondaryLabelColor : .tertiaryLabelColor
        setAccessibilityLabel(viewModel.accessibilityLabel)
        toolTip = viewModel.toolTip
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }
}

/// `Relaunch failed: <message>` in amber under the app's head, with Dismiss.
final class RelaunchFailureLine: NSStackView, ShownElement {
    var onDismiss: () -> Void = {}
    private(set) var elementKey: String?
    let entrance = ElementEntrance.reveal(.layout)

    convenience init(message: String, dismissTitle: String, key: String? = nil) {
        let icon = NSImageView(image: .symbol("exclamationmark.triangle", pointSize: 10, weight: .regular) ?? NSImage())
        icon.contentTintColor = .brimAmber
        icon.hideFromAccessibility()
        icon.setContentCompressionResistancePriority(.required, for: .horizontal)
        let text = PopoverLayout.wrapping(message, .caption2, color: .brimAmber)
        let dismiss = ActionButton(title: dismissTitle)
        dismiss.isBordered = false
        dismiss.attributedTitle = NSAttributedString(
            string: dismissTitle, attributes: [.font: NSFont.preferredFont(forTextStyle: .caption2), .foregroundColor: NSColor.brimAmber])
        dismiss.setContentCompressionResistancePriority(.required, for: .horizontal)
        self.init(views: [icon, text, dismiss])
        alignment = .firstBaseline
        spacing = 4
        edgeInsets = NSEdgeInsets(top: 0, left: 6, bottom: 0, right: 6)
        elementKey = key
        dismiss.onPress = { [weak self] in self?.onDismiss() }
    }
}

final class SessionListRowView: PressableRow, ShownElement {
    let key: Session.Key
    var onAction: (SessionMenuItem.Action) -> Void = { _ in }

    var elementKey: String? { "session-row \(key)" }

    init(_ viewModel: SessionListRowViewModel) {
        key = viewModel.key
        super.init()
        setAccessibilityIdentifier(elementKey)
        cornerRadius = 9
        restingColor = viewModel.isHighlighted ? .secondaryFill(0.18) : .clear
        hoverColor = .secondaryFill(viewModel.isHighlighted ? 0.24 : 0.12)

        let title = NSTextField.label(viewModel.title, .body)
        let glyph = NSImageView(image: MenuBarGlyphImage.make(viewModel.glyph))
        // A template glyph takes the label colour, as in the menu bar.
        glyph.contentTintColor = .labelColor
        glyph.setContentCompressionResistancePriority(.required, for: .horizontal)
        let top = NSStackView(views: [title, PopoverLayout.flexibleSpace(), glyph])
        let caption = RollingNumberLabel(
            viewModel.caption, style: .caption1, color: .secondaryLabelColor, value: viewModel.captionCount.map(Double.init),
            key: "session-row-caption \(viewModel.key)")
        caption.font = .monospacedDigits(.caption1)
        caption.toolTip = viewModel.captionToolTip
        let bottom = NSStackView(views: [caption, PopoverLayout.flexibleSpace(), Self.status(viewModel.status, key: viewModel.key)])
        let bar: NSView =
            switch viewModel.bar {
            case .fill(let fill): ContextBarView(fill: fill, color: .bar(viewModel.level), key: "session-row-bar \(viewModel.key)")
            case .stripes: StripedBarView(height: 6, cornerRadius: 3, key: "session-row-stripes \(viewModel.key)")
            }
        let column = PopoverLayout.column([top, bar, bottom], spacing: 6)
        addPinned(column, insets: NSEdgeInsets(top: 8, left: 10, bottom: 8, right: 10))

        setAccessibilityLabel(viewModel.accessibilityLabel)
        setAccessibilityHelp([viewModel.accessibilityHint, viewModel.captionToolTip].compactMap { $0 }.joined(separator: " "))
        menu = .session(viewModel.menu) { [weak self] in self?.onAction($0) }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Responding and the time since are different elements, so one fades in as the other goes.
    private static func status(_ status: SessionStatus, key: Session.Key) -> NSView {
        let view = ElementStack()
        switch status {
        case .responding(let text):
            let dot = IdleSymbolView(image: .symbol("circle.fill", pointSize: 6, weight: .regular) ?? NSImage(), effect: .pulse)
            dot.contentTintColor = .brimBlue
            view.setViews([dot, NSTextField.label(text, .caption1, color: .secondaryLabelColor)], in: .leading)
            view.spacing = 4
            view.elementKey = "session-row-responding \(key)"
        case .text(let text):
            view.setViews([NSTextField.label(text, .caption1, color: .secondaryLabelColor)], in: .leading)
            view.elementKey = "session-row-since \(key)"
        }
        return view
    }
}

final class ContextBarView: NSView, ShownElement {
    let elementKey: String?
    private let fill: Double
    private let color: NSColor
    private let easing = FillEasing()
    var elementValue: Double? { fill }
    var drawnFill: Double { easing.drawn(fill) }

    init(fill: Double, color: NSColor, key: String) {
        self.fill = fill
        self.color = color
        elementKey = key
        super.init(frame: .zero)
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 6) }

    func ease(_ value: EasedValue, from old: any ShownElement, with motion: MotionPlayer) {
        easing.ease(from: (old as? ContextBarView)?.drawnFill ?? value.from, on: self, with: motion)
    }

    func carryOn(from old: any ShownElement, with motion: MotionPlayer) {
        guard let old = old as? ContextBarView else { return }
        easing.carryOn(old.easing, on: self)
    }

    override func draw(_ dirtyRect: NSRect) {
        let radius = bounds.height / 2
        NSColor.quaternaryFill(1).setFill()
        NSBezierPath(roundedRect: bounds, xRadius: radius, yRadius: radius).fill()
        let width = bounds.width * min(max(drawnFill, 0), 1)
        guard width > 0 else { return }
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: 0, y: 0, width: max(width, bounds.height), height: bounds.height), xRadius: radius, yRadius: radius)
            .fill()
    }
}
