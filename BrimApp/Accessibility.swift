import Cocoa

extension NSAccessibilityElement {
    /// Text that a drawn view reads as one element. The view keeps it: one made on each query is gone before VoiceOver reads it.
    static func text(_ label: String, in parent: NSView) -> NSAccessibilityElement {
        let element = NSAccessibilityElement()
        element.setAccessibilityRole(.staticText)
        element.setAccessibilityLabel(label)
        element.setAccessibilityParent(parent)
        return element
    }
}

extension NSView {
    /// Makes the view one element VoiceOver reads by its label without stepping into its pieces; what their tooltips
    /// explain goes in `help`, read after a pause. Without `help`, the view's own tooltip is its help.
    func readAsOne(_ role: NSAccessibility.Role, label: String? = nil, help: [String?] = []) {
        setAccessibilityElement(true)
        setAccessibilityRole(role)
        if let label { setAccessibilityLabel(label) }
        let help = help.compactMap { $0 }
        if !help.isEmpty { setAccessibilityHelp(help.joined(separator: " ")) }
        setAccessibilityChildren([])
    }
}

extension NSControl {
    /// Hides a decoration from VoiceOver, which meets a control through its cell.
    func hideFromAccessibility() {
        setAccessibilityElement(false)
        cell?.setAccessibilityElement(false)
    }
}

/// Shows a view that VoiceOver reads as one text by its label, without reading the view's own text again.
final class SpokenTextView: NSView {
    init(_ content: NSView, label: String) {
        super.init(frame: .zero)
        addPinned(content)
        readAsOne(.staticText, label: label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
}

extension NSEvent {
    /// Space, Return and Enter: the keys that press a button.
    static let buttonPressKeys: Set<UInt16> = [49, 36, 76]

    /// One of `keys` pressed once without a modifier, as a button takes it: a held key doesn't press again.
    func isPlainPress(of keys: Set<UInt16>) -> Bool {
        let modifiers = modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting([.numericPad, .function, .capsLock])
        return !isARepeat && modifiers.isEmpty && keys.contains(keyCode)
    }
}

/// Posts to assistive apps; a view keeps one so tests can read what it posts.
typealias AccessibilityPost = (Any, NSAccessibility.Notification, [NSAccessibility.NotificationUserInfoKey: Any]?) -> Void

extension NSView {
    /// Has VoiceOver read the texts out, wherever its cursor is, as one announcement: each would cut off the one before.
    /// It's posted to the window, or the app outside one, as VoiceOver doesn't speak an announcement posted to a view.
    func announce(_ texts: [String], with post: AccessibilityPost) {
        guard !texts.isEmpty else { return }
        let element: Any = window ?? NSApp as Any
        post(element, .announcementRequested, [.announcement: texts.joined(separator: "\n"), .priority: NSAccessibilityPriorityLevel.high.rawValue])
    }
}
