import Cocoa

/// Runs an idle animation while its view's window is on screen and Reduce Motion is off, following both as they change.
/// A closed panel is only ordered out, keeping its views in their window, so being in one isn't enough.
@MainActor
final class IdleMotion: NSObject {
    private let reduceMotion: () -> Bool
    private let isOnScreen: @MainActor (NSWindow) -> Bool
    private weak var window: NSWindow?
    private let start: () -> Void
    private let stop: () -> Void
    private var isShown = false
    private(set) var isRunning = false

    init(
        reduceMotion: @escaping () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion },
        isOnScreen: @escaping @MainActor (NSWindow) -> Bool = { $0.occlusionState.contains(.visible) },
        center: NotificationCenter = NSWorkspace.shared.notificationCenter, start: @escaping () -> Void, stop: @escaping () -> Void
    ) {
        self.reduceMotion = reduceMotion
        self.isOnScreen = isOnScreen
        self.start = start
        self.stop = stop
        super.init()
        center.addObserver(self, selector: #selector(settingChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    func follow(_ window: NSWindow?) {
        let windows = NotificationCenter.default
        if let followed = self.window {
            windows.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: followed)
        }
        self.window = window
        if let window {
            windows.addObserver(self, selector: #selector(occlusionChanged), name: NSWindow.didChangeOcclusionStateNotification, object: window)
        }
        occlusionChanged()
    }

    @objc private func occlusionChanged() {
        update(isShown: window.map(isOnScreen) ?? false)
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
