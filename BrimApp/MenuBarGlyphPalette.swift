import BrimCore
import Cocoa

/// The glyph's tones as colours for a light or dark menu bar; all black for a template, which the menu bar tints.
struct MenuBarGlyphPalette {
    private let isTemplate: Bool
    private let isDark: Bool

    init(isTemplate: Bool, appearance: NSAppearance) {
        self.isTemplate = isTemplate
        isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }

    func color(for tone: MenuBarGlyph.Tone) -> NSColor {
        if isTemplate { return .black }
        return switch (tone, isDark) {
        case (.neutral, false): NSColor(srgbRed: 0.12, green: 0.12, blue: 0.12, alpha: 1)
        case (.neutral, true): NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        case (.amber, false): NSColor(srgbRed: 0.72, green: 0.41, blue: 0.04, alpha: 1)
        case (.amber, true): NSColor(srgbRed: 1, green: 0.70, blue: 0.24, alpha: 1)
        case (.red, false): NSColor(srgbRed: 0.80, green: 0.24, blue: 0.07, alpha: 1)
        case (.red, true): NSColor(srgbRed: 1, green: 0.44, blue: 0.31, alpha: 1)
        case (.onRed, false): NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)
        case (.onRed, true): NSColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1)
        }
    }
}
