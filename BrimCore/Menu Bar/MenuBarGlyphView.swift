/// Shows the menu bar item's glyph. Its presenter calls it only when the glyph changes.
@MainActor
public protocol MenuBarGlyphView: AnyObject {
    func display(_ glyph: MenuBarGlyph)
}
