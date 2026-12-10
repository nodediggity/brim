import BrimCore
import Cocoa

/// The one Compare window, beside the Simulator: the pickers and the comparison. It keeps its frame across launches.
final class CompareWindowController: NSWindowController, NSWindowDelegate, CompareWindowView {
    let content = CompareContentView()
    var onWillShow: () -> Void = {}
    /// Presents what changed while the window shows.
    var refresh: () -> Void = {}

    static let frameName = "Compare"

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1040, height: 780), styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 860, height: 620)
        super.init(window: window)
        window.contentView = PaneScrollView(content)
        window.delegate = self
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The frame's name is held only while the window shows, since AppKit lets one window at a time hold it.
    override func showWindow(_ sender: Any?) {
        onWillShow()
        if let window, window.frameAutosaveName.isEmpty {
            if !window.setFrameUsingName(Self.frameName) { window.center() }
            window.setFrameAutosaveName(Self.frameName)
        }
        super.showWindow(sender)
    }

    func windowWillClose(_ notification: Notification) {
        window?.setFrameAutosaveName("")
    }

    func display(_ viewModel: CompareWindowViewModel) {
        window?.title = viewModel.windowTitle
        content.display(viewModel.content)
    }
}
