import BrimCore
import Cocoa

/// Shows the glyph as the status item's image, with its accessibility label.
final class StatusItemGlyphView: MenuBarGlyphView {
    private let statusItem: NSStatusItem

    init(statusItem: NSStatusItem) {
        self.statusItem = statusItem
    }

    func display(_ glyph: MenuBarGlyph) {
        guard let button = statusItem.button else { return }
        button.image = MenuBarGlyphImage.make(glyph)
        button.setAccessibilityLabel(glyph.accessibilityLabel)
    }
}
