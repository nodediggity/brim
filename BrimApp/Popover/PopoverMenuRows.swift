import BrimCore
import Cocoa

final class PopoverMenuRows: NSStackView, PopoverMenuView {
    var onOpenInspector: () -> Void = {}
    var onShowSettings: () -> Void = {}
    var onQuit: () -> Void = {}

    let debugMenu = NSMenu()
    private let latency = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    private let openInspectorRow = MenuRow()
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
        settingsRow.onPress = { [weak self] in self?.onShowSettings() }
        debugRow.onPress = { [weak self] in self?.showDebugMenu() }
        quitRow.onPress = { [weak self] in self?.onQuit() }
        latency.isEnabled = false
        debugMenu.addItem(latency)
        let divider = NSBox()
        divider.boxType = .separator
        let inset = NSView()
        inset.addPinned(divider, insets: NSEdgeInsets(top: 4, left: 10, bottom: 4, right: 10))
        for row in [openInspectorRow, inset, settingsRow, debugRow, quitRow] {
            addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: widthAnchor, constant: -12).isActive = true
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var rows: [PressableRow] { [openInspectorRow, settingsRow, debugRow, quitRow] }

    func display(_ viewModel: PopoverMenuViewModel) {
        openInspectorRow.show(title: viewModel.openInspectorTitle, shortcut: "⌘I", titleColor: .labelColor)
        openInspectorRow.isEnabled = viewModel.canOpenInspector
        settingsRow.show(title: viewModel.settingsTitle, shortcut: "⌘,", titleColor: .labelColor)
        debugRow.show(title: viewModel.debugTitle, shortcut: nil, titleColor: .secondaryLabelColor)
        quitRow.show(title: viewModel.quitTitle, shortcut: "⌘Q", titleColor: .labelColor)
        latency.title = viewModel.latency
    }

    /// ⌘I belongs to the row, so it works only while the rows show.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        guard event.modifierFlags.intersection([.command, .option, .control, .shift]) == .command, event.charactersIgnoringModifiers == "i",
              !isHiddenOrHasHiddenAncestor
        else { return super.performKeyEquivalent(with: event) }
        openInspectorRow.press()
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
