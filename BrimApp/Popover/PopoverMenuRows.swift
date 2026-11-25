import BrimCore
import Cocoa

/// The rows under the content: Debug, which opens the demo's items and the event latency, and Quit.
final class PopoverMenuRows: NSStackView, PopoverMenuView {
    var onStartDemo: () -> Void = {}
    var onStopDemo: () -> Void = {}
    var onQuit: () -> Void = {}

    private(set) var debugMenu = NSMenu()
    private let debugRow = MenuRow()
    private let quitRow = MenuRow()

    init() {
        super.init(frame: .zero)
        orientation = .vertical
        alignment = .leading
        spacing = 0
        edgeInsets = NSEdgeInsets(top: 6, left: 6, bottom: 6, right: 6)
        debugRow.onPress = { [weak self] in self?.showDebugMenu() }
        quitRow.onPress = { [weak self] in self?.onQuit() }
        for row in [debugRow, quitRow] {
            addArrangedSubview(row)
            row.widthAnchor.constraint(equalTo: widthAnchor, constant: -12).isActive = true
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    var rows: [PressableRow] { [debugRow, quitRow] }

    func display(_ viewModel: PopoverMenuViewModel) {
        debugRow.show(title: viewModel.debugTitle, shortcut: nil, titleColor: .secondaryLabelColor)
        quitRow.show(title: viewModel.quitTitle, shortcut: "⌘Q", titleColor: .labelColor)

        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(ClosureMenuItem(title: viewModel.startDemoTitle) { [weak self] in self?.onStartDemo() })
        let stop = ClosureMenuItem(title: viewModel.stopDemoTitle) { [weak self] in self?.onStopDemo() }
        stop.isEnabled = viewModel.canStopDemo
        menu.addItem(stop)
        menu.addItem(.separator())
        let latency = NSMenuItem(title: viewModel.latency, action: nil, keyEquivalent: "")
        latency.isEnabled = false
        menu.addItem(latency)
        debugMenu = menu
    }

    private func showDebugMenu() {
        debugMenu.popUp(positioning: nil, at: NSPoint(x: 0, y: debugRow.bounds.minY), in: debugRow)
    }
}

/// A menu row: its title on the left, its shortcut in secondary on the right, an accent highlight on hover.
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

/// A menu item that runs a closure.
final class ClosureMenuItem: NSMenuItem {
    private let run: () -> Void

    init(title: String, run: @escaping () -> Void) {
        self.run = run
        super.init(title: title, action: #selector(runAction), keyEquivalent: "")
        target = self
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func runAction() {
        run()
    }
}
