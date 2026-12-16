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

/// Posts to assistive apps; a view keeps one so tests can read what it posts.
typealias AccessibilityPost = (Any, NSAccessibility.Notification, [NSAccessibility.NotificationUserInfoKey: Any]?) -> Void

extension NSView {
    /// Has VoiceOver read each text out, wherever its cursor is. It's posted to the window, or the app outside one:
    /// VoiceOver doesn't speak an announcement posted to a view.
    func announce(_ texts: [String], with post: AccessibilityPost) {
        let element: Any = window ?? NSApp as Any
        for text in texts { post(element, .announcementRequested, [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue]) }
    }
}
