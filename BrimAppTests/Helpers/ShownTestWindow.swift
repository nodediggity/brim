import AppKit

/// A window that tells its views it's on screen and in view without ever being ordered in, so what runs only while
/// shown runs and nothing appears. `hide()` tells them it's gone, as ordering out does.
final class ShownTestWindow: NSWindow {
    private var isShown = true

    override var isVisible: Bool { isShown }
    override var occlusionState: NSWindow.OcclusionState { isShown ? .visible : [] }

    convenience init(contentRect: NSRect, styleMask: NSWindow.StyleMask = []) {
        self.init(contentRect: contentRect, styleMask: styleMask, backing: .buffered, defer: true)
        isReleasedWhenClosed = false
    }

    func hide() {
        isShown = false
        NotificationCenter.default.post(name: NSWindow.didChangeOcclusionStateNotification, object: self)
    }
}
