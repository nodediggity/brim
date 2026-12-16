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
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel(label)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func accessibilityChildren() -> [Any]? { [] }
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
