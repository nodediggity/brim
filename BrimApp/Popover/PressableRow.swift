import BrimCore
import Cocoa

/// A row that acts as a button: a click or VoiceOver's press runs `onPress`, and hovering highlights it when it has a
/// hover colour. A disabled row is dimmed and does neither.
class PressableRow: RoundedBackgroundView {
    var onPress: () -> Void = {}
    var restingColor: NSColor = .clear { didSet { updateFill() } }
    var hoverColor: NSColor? { didSet { updateFill() } }
    var isEnabled = true {
        didSet {
            alphaValue = isEnabled ? 1 : 0.45
            setAccessibilityEnabled(isEnabled)
            updateFill()
        }
    }

    private var isHovered = false {
        didSet {
            if isHovered != oldValue { motion.crossFade(self, as: .hover) }
            updateFill()
        }
    }
    var motion = MotionPlayer()

    init() {
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func accessibilityChildren() -> [Any]? { [] }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }

    override func mouseEntered(with event: NSEvent) { isHovered = true }
    override func mouseExited(with event: NSEvent) { isHovered = false }

    /// A window that closes or loses key under the pointer doesn't tell the row the pointer left, so the hover would
    /// still show when it next opens.
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.didResignKeyNotification, object: window)
        if let newWindow {
            center.addObserver(self, selector: #selector(clearHover), name: NSWindow.didResignKeyNotification, object: newWindow)
        }
    }

    @objc private func clearHover() { isHovered = false }

    override func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) {
            press()
        }
    }

    override func accessibilityPerformPress() -> Bool {
        press()
        return true
    }

    /// Under VoiceOver the focus follows its cursor, so a redrawn screen can give it back. Otherwise, without Full Keyboard
    /// Access the keyboard passes rows by, as it passes buttons.
    static let systemKeyboardReach = { NSApp.isFullKeyboardAccessEnabled || NSWorkspace.shared.isVoiceOverEnabled }
    static var keyboardReaches: () -> Bool = systemKeyboardReach

    override var acceptsFirstResponder: Bool { isEnabled && Self.keyboardReaches() }
    override var canBecomeKeyView: Bool { acceptsFirstResponder && !isHiddenOrHasHiddenAncestor }
    override var focusRingMaskBounds: NSRect { bounds }

    override func drawFocusRingMask() {
        NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
    }

    override func keyDown(with event: NSEvent) {
        let presses: Set<UInt16> = [49, 36, 76]
        guard presses.contains(event.keyCode) else { return super.keyDown(with: event) }
        press()
    }

    func press() {
        guard isEnabled else { return }
        onPress()
    }

    func setRow(_ leading: [NSView], trailing: [NSView], padding: NSSize) {
        let row = NSStackView(views: leading + [PopoverLayout.flexibleSpace()] + trailing)
        row.spacing = 6
        row.edgeInsets = NSEdgeInsets(top: padding.height, left: padding.width, bottom: padding.height, right: padding.width)
        subviews.forEach { $0.removeFromSuperview() }
        addPinned(row)
    }

    private func updateFill() {
        fillColor = isHovered && isEnabled ? hoverColor ?? restingColor : restingColor
    }
}
