import Cocoa

/// A button that runs `onPress`.
class ActionButton: NSButton {
    var onPress: () -> Void = {}

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        target = self
        action = #selector(runAction)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// A push button, as `NSButton(title:target:action:)` makes.
    convenience init(title: String, onPress: @escaping () -> Void = {}) {
        self.init(title: title, target: nil, action: nil)
        self.onPress = onPress
        target = self
        action = #selector(runAction)
    }

    @objc private func runAction() {
        onPress()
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
