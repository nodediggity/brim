import BrimCore
import Cocoa

/// Run A's picker, the swap between them, and run B's picker, which is tinted as the change.
final class ComparePickersView: NSView {
    var onPickA: (Session.Key) -> Void = { _ in }
    var onPickB: (Session.Key) -> Void = { _ in }
    var onSwap: () -> Void = {}

    let a = RunPickerView(isChange: false)
    let b = RunPickerView(isChange: true)
    let swap = ActionButton(title: "")

    init() {
        super.init(frame: .zero)
        a.onPick = { [weak self] in self?.onPickA($0) }
        b.onPick = { [weak self] in self?.onPickB($0) }
        swap.onPress = { [weak self] in self?.onSwap() }
        swap.isBordered = false
        swap.image = .symbol("arrow.right", pointSize: NSFont.preferredFont(forTextStyle: .title2).pointSize, weight: .regular)
        swap.contentTintColor = .secondaryLabelColor
        swap.imagePosition = .imageOnly
        swap.setContentHuggingPriority(.required, for: .horizontal)
        let row = NSStackView(views: [a, swap, b])
        row.spacing = 14
        row.alignment = .centerY
        a.widthAnchor.constraint(equalTo: b.widthAnchor).isActive = true
        addPinned(row)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func display(_ viewModel: ComparePickersViewModel) {
        a.display(viewModel.a, entries: viewModel.entries)
        b.display(viewModel.b, entries: viewModel.entries)
        swap.toolTip = viewModel.swapToolTip
        swap.setAccessibilityLabel(viewModel.swapAccessibilityLabel)
    }
}

/// A bordered box naming a run, or asking for one, that opens a menu of the runs, by a click, VoiceOver's press, or
/// Space, Return or Down Arrow once Tab has reached it.
final class RunPickerView: NSView {
    var onPick: (Session.Key) -> Void = { _ in }
    /// Pops the menu up under the picker; tests replace it, since a menu that pops up runs until it closes.
    var showMenu: (NSMenu, RunPickerView) -> Void = { menu, picker in menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: picker) }
    private(set) var menuOfRuns = NSMenu()
    private let isChange: Bool
    private let badge = RoundedBackgroundView()
    private let badgeLabel = NSTextField.label("", .headline)
    private let title = NSTextField.label("", .headline)
    private let detail = NSTextField.label("", .callout, color: .secondaryLabelColor)

    init(isChange: Bool) {
        self.isChange = isChange
        super.init(frame: .zero)
        badge.cornerRadius = 6
        badge.fillColor = isChange ? .brimBlue : .secondaryFill(0.3)
        badgeLabel.textColor = isChange ? .white : .labelColor
        badgeLabel.alignment = .center
        badge.translatesAutoresizingMaskIntoConstraints = false
        badgeLabel.translatesAutoresizingMaskIntoConstraints = false
        badge.addSubview(badgeLabel)
        NSLayoutConstraint.activate([
            badge.widthAnchor.constraint(equalToConstant: 28), badge.heightAnchor.constraint(equalToConstant: 28),
            badgeLabel.centerXAnchor.constraint(equalTo: badge.centerXAnchor), badgeLabel.centerYAnchor.constraint(equalTo: badge.centerYAnchor),
        ])
        let titles = NSStackView(views: [title, detail])
        titles.orientation = .vertical
        titles.alignment = .leading
        titles.spacing = 2
        let chevron = NSImageView(image: .symbol("chevron.down", pointSize: 13, weight: .regular) ?? NSImage())
        chevron.contentTintColor = .secondaryLabelColor
        chevron.setContentHuggingPriority(.required, for: .horizontal)
        let row = NSStackView(views: [badge, titles, PopoverLayout.flexibleSpace(), chevron])
        row.spacing = 12
        row.alignment = .centerY
        addPinned(row, insets: NSEdgeInsets(uniform: 12))
        setAccessibilityElement(true)
        setAccessibilityRole(.popUpButton)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func accessibilityChildren() -> [Any]? { [] }

    func display(_ picker: ComparePickersViewModel.Picker, entries: [ComparePickersViewModel.Entry]) {
        badgeLabel.stringValue = picker.badge
        title.stringValue = picker.title
        title.textColor = picker.isChosen ? .labelColor : .secondaryLabelColor
        detail.stringValue = picker.detail ?? ""
        detail.isHidden = picker.detail == nil
        detail.toolTip = picker.detailToolTip
        setAccessibilityLabel(picker.accessibilityLabel)
        setAccessibilityValue(picker.accessibilityValue)
        menuOfRuns = NSMenu()
        for entry in entries {
            let item = ClosureMenuItem(title: entry.title) { [weak self] in self?.onPick(entry.key) }
            item.subtitle = entry.detail
            item.state = entry.key == picker.chosen ? .on : .off
            menuOfRuns.addItem(item)
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        let box = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 12, yRadius: 12)
        if isChange {
            NSColor.scaled(.brimBlue, 0.08).setFill()
            box.fill()
        }
        (isChange ? NSColor.scaled(.brimBlue, 0.6) : .secondaryFill(0.35)).setStroke()
        box.lineWidth = 1
        box.stroke()
    }

    override var acceptsFirstResponder: Bool { true }
    override var canBecomeKeyView: Bool { !isHiddenOrHasHiddenAncestor }
    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: 12, yRadius: 12).fill()
    }

    override func keyDown(with event: NSEvent) {
        let downArrow: UInt16 = 125
        guard event.isPlainPress(of: NSEvent.buttonPressKeys.union([downArrow])) else { return super.keyDown(with: event) }
        showMenu(menuOfRuns, self)
    }

    override func mouseDown(with event: NSEvent) {
        showMenu(menuOfRuns, self)
    }

    override func accessibilityPerformPress() -> Bool {
        showMenu(menuOfRuns, self)
        return true
    }
}
