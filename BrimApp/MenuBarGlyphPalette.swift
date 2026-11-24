import BrimCore
import Cocoa

/// The glyph's tones as colours for a light or dark menu bar; all black for a template, which the menu bar tints.
struct MenuBarGlyphPalette {
    private let tones: Tones?

    init(isTemplate: Bool, appearance: NSAppearance) {
        tones = isTemplate ? nil : appearance.isDark ? .dark : .light
    }

    func color(for tone: MenuBarGlyph.Tone) -> NSColor {
        tones?.color(for: tone) ?? .black
    }

    private struct Tones {
        static let light = Tones(
            neutral: NSColor(srgbRed: 0.12, green: 0.12, blue: 0.12, alpha: 1),
            amber: NSColor(srgbRed: 0.72, green: 0.41, blue: 0.04, alpha: 1),
            red: NSColor(srgbRed: 0.80, green: 0.24, blue: 0.07, alpha: 1),
            onRed: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        static let dark = Tones(
            neutral: NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1),
            amber: NSColor(srgbRed: 1, green: 0.70, blue: 0.24, alpha: 1),
            red: NSColor(srgbRed: 1, green: 0.44, blue: 0.31, alpha: 1),
            onRed: NSColor(srgbRed: 0.1, green: 0.1, blue: 0.1, alpha: 1))

        let neutral, amber, red, onRed: NSColor

        func color(for tone: MenuBarGlyph.Tone) -> NSColor {
            switch tone {
            case .neutral: neutral
            case .amber: amber
            case .red: red
            case .onRed: onRed
            }
        }
    }
}

extension NSAppearance {
    var isDark: Bool {
        bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    }
}
