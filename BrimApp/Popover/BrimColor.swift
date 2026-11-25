import Cocoa

/// The design's colours, each switching with the appearance it is drawn in. Amber and red are the glyph's.
extension NSColor {
    static let brimAmber = designColor(light: (0.72, 0.41, 0.04), dark: (1.0, 0.70, 0.24))
    static let brimRed = designColor(light: (0.80, 0.24, 0.07), dark: (1.0, 0.44, 0.31))
    static let brimBlue = designColor(light: (0.23, 0.36, 0.86), dark: (0.48, 0.64, 1.0))

    private static func designColor(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { appearance in
            let (red, green, blue) = appearance.isDark ? dark : light
            return NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
        }
    }
}

/// A rounded rectangle filled in `draw(_:)`, so snapshots, which draw views without their layers, show it.
class RoundedBackgroundView: NSView {
    var fillColor: NSColor = .clear { didSet { needsDisplay = true } }
    var cornerRadius: CGFloat = 0 { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        fillColor.setFill()
        NSBezierPath(roundedRect: bounds, xRadius: cornerRadius, yRadius: cornerRadius).fill()
    }
}

extension NSImage {
    static func symbol(_ name: String, pointSize: CGFloat, weight: NSFont.Weight) -> NSImage? {
        NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight))
    }
}
