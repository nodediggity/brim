import BrimCore
import Cocoa

/// Shows the glyph's text beside the status item's symbol, and its accessibility label.
final class StatusItemGlyphView: MenuBarGlyphView {
    private let statusItem: NSStatusItem

    init(statusItem: NSStatusItem) {
        self.statusItem = statusItem
    }

    func display(_ glyph: MenuBarGlyph) {
        guard let button = statusItem.button else { return }
        button.title = glyph.rows.map(\.text).joined(separator: " ")
        button.setAccessibilityLabel(glyph.accessibilityLabel)
    }
}
