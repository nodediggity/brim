import Cocoa

/// The window hanging from the status item, which Brim places and dismisses itself. It takes key so its controls
/// and Escape work, without a title bar or the app's windows coming forward.
final class MenuBarPanel: NSPanel {
    var onCancel: () -> Void = {}

    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        isFloatingPanel = true
        level = .popUpMenu
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onCancel()
    }
}

/// Where the panel goes: its top edge on the item's bottom, its left edge under the item's, slid left at the
/// screen's right edge and never past its left, 8 from either.
enum MenuBarPanelPlacement {
    static let margin: CGFloat = 8

    static func origin(for size: CGSize, under item: CGRect, in visible: CGRect) -> CGPoint {
        let x = max(min(item.minX, visible.maxX - margin - size.width), visible.minX + margin)
        return CGPoint(x: x, y: item.minY - size.height)
    }

    /// The height the panel can take below the item, 8 short of the screen's bottom.
    static func room(under item: CGRect, in visible: CGRect) -> CGFloat {
        item.minY - visible.minY - margin
    }
}

/// Shows and closes the panel under the status item. A click outside takes key from the panel, which closes it.
final class MenuBarPanelController: NSObject, NSWindowDelegate {
    let panel = MenuBarPanel()
    var onEscape: () -> Void = {}
    /// Told before the panel is shown and sized, with the height it has room for.
    var onWillShow: (CGFloat) -> Void = { _ in }
    private weak var button: NSStatusBarButton?
    private let content: NSViewController

    init(content: NSViewController) {
        self.content = content
        super.init()
        let background = NSVisualEffectView()
        background.material = .popover
        background.state = .active
        background.wantsLayer = true
        background.layer?.cornerRadius = 12
        background.layer?.masksToBounds = true
        let container = NSViewController()
        container.view = background
        container.addChild(content)
        content.view.frame = background.bounds
        content.view.autoresizingMask = [.width, .height]
        background.addSubview(content.view)
        background.frame = CGRect(origin: .zero, size: content.view.fittingSize == .zero ? content.view.frame.size : content.view.fittingSize)
        panel.contentViewController = container
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.onEscape() }
    }

    var isShown: Bool { panel.isVisible }

    func toggle(under button: NSStatusBarButton) {
        isShown ? close() : show(under: button)
    }

    private func show(under button: NSStatusBarButton) {
        guard let window = button.window else { return }
        let item = window.convertToScreen(button.convert(button.bounds, to: nil))
        let visible = (window.screen ?? NSScreen.main)?.visibleFrame ?? item
        onWillShow(MenuBarPanelPlacement.room(under: item, in: visible))
        content.view.layoutSubtreeIfNeeded()
        panel.setContentSize(content.view.fittingSize)
        let size = panel.frame.size
        panel.setFrameOrigin(MenuBarPanelPlacement.origin(for: size, under: item, in: visible))
        self.button = button
        button.highlight(true)
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }

    /// Takes the content's size; a window keeps its top edge when its content is resized, so it stays under the item.
    func fitToContent() {
        guard isShown else { return }
        content.view.layoutSubtreeIfNeeded()
        panel.setContentSize(content.view.fittingSize)
    }

    func close() {
        panel.orderOut(nil)
        button?.highlight(false)
        button = nil
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }
}
