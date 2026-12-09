/// Where the menu bar's glyph is displayed; the app draws it.
@MainActor
public protocol MenuBarGlyphView: AnyObject {
    func display(_ glyph: MenuBarGlyph)
}
