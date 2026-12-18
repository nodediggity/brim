import Cocoa

/// A window beside the Simulator for a pane, 1040 by 780 at first and then where it was left, its frame kept across
/// launches under its name.
class PaneWindowController: NSWindowController, NSWindowDelegate {
    var onWillShow: () -> Void = {}
    /// Presents the pane as the window is shown, and on each refresh while it shows.
    var present: () -> Void = {}
    /// Puts the window on screen in front, with Brim active, as it has no Dock icon.
    var orderFront: (NSWindow) -> Void = AppDependencies.orderFrontActive
    private(set) var isShown = false
    private let frameName: String

    init(frameName: String, minimumHeight: CGFloat) {
        self.frameName = frameName
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1040, height: 780), styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 860, height: minimumHeight)
        super.init(window: window)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The frame's name is held only while the window shows, since AppKit lets one window at a time hold it.
    override func showWindow(_ sender: Any?) {
        onWillShow()
        present()
        guard let window else { return }
        let opens = !isShown
        if window.frameAutosaveName.isEmpty {
            if !window.setFrameUsingName(frameName) { window.center() }
            window.setFrameAutosaveName(frameName)
        }
        isShown = true
        orderFront(window)
        // AppKit focuses the first control as the window opens; its focus ring should show only once the keyboard moves.
        if opens { window.makeFirstResponder(nil) }
    }

    /// Presents what changed while the window shows.
    func refresh() {
        if isShown { present() }
    }

    func windowWillClose(_ notification: Notification) {
        isShown = false
        window?.setFrameAutosaveName("")
    }
}
