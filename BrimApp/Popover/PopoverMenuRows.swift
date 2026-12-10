import BrimCore
import Cocoa

final class PopoverMenuRows: NSStackView, PopoverMenuView {
    var onOpenInspector: () -> Void = {}
    var onCompare: () -> Void = {}
    var onShowSettings: () -> Void = {}
    var onQuit: () -> Void = {}

    let debugMenu = NSMenu()
    private let latency = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let openInspectorRow = MenuRow()
    private let compareRow = MenuRow()
    private let settingsRow = MenuRow()
    private let debugRow = MenuRow()
    private let quitRow = MenuRow()

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 0
        edgeInsets = NSEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        openInspectorRow.onPress = { [weak self] in self?.onOpenInspector() }
        compareRow.onPress = { [weak self] in self?.onCompare() }
        settingsRow.onPress = { [weak self] in self?.onShowSettings() }
        debugRow.onPress = { [weak self] in self?.showDebugMenu() }
        quitRow.onPress = { [weak self] in self?.onQuit() }
        latency.isEnabled = false
        debugMenu.addItem(latency)
        let divider = NSBox()
        divider.boxType = .separator
        let inset = NSView()
        inset.addPinned(divider, insets: NSEdgeInsets(top: 4, left: 10, bottom: 4, right: 10))
        for row in [openInspectorRow, compareRow, inset, settingsRow, debugRow, quitRow] {
            addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: widthAnchor, constant: -12).isActive = true
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var rows: [PressableRow] { [openInspectorRow, compareRow, settingsRow, debugRow, quitRow] }

    func display(_ viewModel: PopoverMenuViewModel) {
        openInspectorRow.show(title: viewModel.openInspectorTitle, shortcut: "⌘I", titleColor: .labelColor)
        openInspectorRow.isEnabled = viewModel.canOpenInspector
        compareRow.show(title: viewModel.compareTitle, shortcut: "⌘K", titleColor: .labelColor)
        compareRow.toolTip = viewModel.compareToolTip
        compareRow.isEnabled = viewModel.canCompare
        settingsRow.show(title: viewModel.settingsTitle, shortcut: "⌘,", titleColor: .labelColor)
        debugRow.show(title: viewModel.debugTitle, shortcut: nil, titleColor: .secondaryLabelColor)
        quitRow.show(title: viewModel.quitTitle, shortcut: "⌘Q", titleColor: .labelColor)
        latency.title = viewModel.latency
    }

    /// ⌘I and ⌘K belong to their rows, so they work only while the rows show.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let rows = ["i": openInspectorRow, "k": compareRow]
        guard event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command,
              let row = event.charactersIgnoringModifiers.flatMap({ rows[$0] }), !isHiddenOrHasHiddenAncestor
        else { return super.performKeyEquivalent(with: event) }
        row.press()
        return true
    }

    private func showDebugMenu() {
        debugMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: debugRow.bounds.minY), in: debugRow)
    }
}

private final class MenuRow: PressableRow {
    override init() {
        super.init()
        cornerRadius = 6
        hoverColor = NSColor.controlAccentColor.withAlphaComponent(0.25)
    }

    func show(title: String, shortcut: String?, titleColor: NSColor) {
        setRow(
            [NSTextField.label(title, .body, color: titleColor)],
            trailing: shortcut.map { [NSTextField.label($0, .body, color: .secondaryLabelColor)] } ?? [],
            padding: NSSize(width: 10, height: 5))
        setAccessibilityLabel(title)
    }
}
