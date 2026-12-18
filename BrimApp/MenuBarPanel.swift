import BrimCore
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
        autorecalculatesKeyViewLoop = true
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

    static func room(under item: CGRect, in visible: CGRect) -> CGFloat {
        item.minY - visible.minY - margin
    }
}

/// Shows and closes the panel under the status item. A click outside takes key from the panel, which closes it.
final class MenuBarPanelController: NSObject, NSWindowDelegate {
    let panel = MenuBarPanel()
    var onEscape: () -> Void = {}
    /// Presents what changed while the panel is shown.
    var refresh: () -> Void = {}
    /// Told before the panel is shown and sized, with the height it has room for and the screen's visible height.
    var onWillShow: (_ room: CGFloat, _ screenHeight: CGFloat) -> Void = { _, _ in }
    private weak var button: NSStatusBarButton?
    /// Where the panel was last shown: under the item, on the screen's visible frame.
    private var placement: (item: CGRect, visible: CGRect)?
    let content: NSViewController
    var motion = MotionPlayer()
    private let frameAnimator = WindowFrameAnimator()
    var isAnimating: Bool { frameAnimator.isRunning }
    var animationClock: AnimationClock {
        get { frameAnimator.clock }
        set { frameAnimator.clock = newValue }
    }
    /// Puts the panel on screen in front, with Brim active so it takes key.
    var orderFront: (NSPanel) -> Void = { panel in
        NSApp.activate()
        panel.makeKeyAndOrderFront(nil)
    }
    var orderOut: (NSPanel) -> Void = { $0.orderOut(nil) }
    private(set) var isShown = false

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
        background.addSubview(content.view)
        // Its own constraints size it; held at the top left as the panel's frame animates to that size.
        content.view.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            content.view.topAnchor.constraint(equalTo: background.topAnchor),
            content.view.leadingAnchor.constraint(equalTo: background.leadingAnchor),
        ])
        background.frame = CGRect(origin: .zero, size: content.view.fittingSize == .zero ? content.view.frame.size : content.view.fittingSize)
        panel.contentViewController = container
        panel.delegate = self
        panel.onCancel = { [weak self] in self?.onEscape() }
    }

    func toggle(under button: NSStatusBarButton) {
        isShown ? close() : show(under: button)
    }

    func show(under button: NSStatusBarButton) {
        guard let window = button.window else { return }
        let item = window.convertToScreen(button.convert(button.bounds, to: nil))
        self.button = button
        button.highlight(true)
        show(under: item, in: (window.screen ?? NSScreen.main)?.visibleFrame ?? item)
    }

    /// Hangs the panel from `item`, on a screen whose visible frame is `visible`.
    func show(under item: CGRect, in visible: CGRect) {
        onWillShow(MenuBarPanelPlacement.room(under: item, in: visible), visible.height)
        placement = (item, visible)
        fit()
        isShown = true
        orderFront(panel)
    }

    /// Takes the content's size, still under the item, sliding left as it grows past the screen's edge.
    /// With a kind of motion, the panel animates to the content's size; otherwise it takes it at once.
    func fitToContent(as motion: Motion? = nil) {
        guard isShown else { return }
        fit(as: motion)
    }

    private func fit(as motion: Motion? = nil) {
        panel.contentView?.layoutSubtreeIfNeeded()
        let size = content.view.fittingSize
        guard let placement else {
            panel.setContentSize(size)
            return
        }
        let frame = panel.frameRect(forContentRect: NSRect(origin: .zero, size: size))
        let placed = NSRect(origin: MenuBarPanelPlacement.origin(for: frame.size, under: placement.item, in: placement.visible), size: frame.size)
        // With Reduce Motion the frame doesn't move; what's in it cross-fades.
        if let motion, !self.motion.reducesMotion, let timing = self.motion.timing(of: motion) {
            frameAnimator.animate(panel, to: placed, timing)
        } else if frameAnimator.isRunning {
            frameAnimator.retarget(to: placed)
        } else {
            panel.setFrame(placed, display: true)
        }
    }

    func close() {
        frameAnimator.stop()
        isShown = false
        orderOut(panel)
        button?.highlight(false)
        button = nil
    }

    func windowDidResignKey(_ notification: Notification) {
        close()
    }
}
