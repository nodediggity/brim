import Cocoa

/// Runs an idle animation while its view is shown and Reduce Motion is off, following the setting as it changes.
@MainActor
final class IdleMotion: NSObject {
    private let reduceMotion: () -> Bool
    private let start: () -> Void
    private let stop: () -> Void
    private var isShown = false
    private var isRunning = false

    init(
        reduceMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
        center: NotificationCenter = NSWorkspace.shared.notificationCenter, start: @escaping () -> Void, stop: @escaping () -> Void
    ) {
        self.reduceMotion = reduceMotion
        self.start = start
        self.stop = stop
        super.init()
        center.addObserver(self, selector: #selector(settingChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    @objc private func settingChanged() {
        apply()
    }

    func update(isShown: Bool) {
        self.isShown = isShown
        apply()
    }

    private func apply() {
        let runs = isShown && !reduceMotion()
        guard runs != isRunning else { return }
        isRunning = runs
        runs ? start() : stop()
    }
}
