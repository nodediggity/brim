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
