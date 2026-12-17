import Cocoa

/// The design's colours, each switching with the appearance it is drawn in. Amber and red are the glyph's.
extension NSColor {
    static let brimAmber = designColor(.amber)
    static let brimRed = designColor(.red)
    static let brimBlue = designColor(.blue)

    static func designColor(light: NSColor, dark: NSColor) -> NSColor {
        designColor(DesignTones(light: light, dark: dark))
    }

    /// Increase Contrast is read as the colour is drawn: apps can't make the system's high-contrast appearances to match.
    static func designColor(
        _ tones: DesignTones, increasesContrast: @escaping @Sendable () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast }
    ) -> NSColor {
        NSColor(name: nil) { tones.color(isDark: $0.isDark, increasesContrast: increasesContrast()) }
    }
}

/// A colour's tones for light and dark, and the deeper ones an accent takes under Increase Contrast.
struct DesignTones {
    let light: NSColor
    let dark: NSColor
    var highContrastLight: NSColor?
    var highContrastDark: NSColor?

    func color(isDark: Bool, increasesContrast: Bool) -> NSColor {
        switch (isDark, increasesContrast) {
        case (false, true): highContrastLight ?? light
        case (true, true): highContrastDark ?? dark
        case (false, false): light
        case (true, false): dark
        }
    }

    static let amber = DesignTones(
        light: MenuBarGlyphPalette.Tones.light.amber, dark: MenuBarGlyphPalette.Tones.dark.amber,
        highContrastLight: NSColor(srgbRed: 0.45, green: 0.23, blue: 0, alpha: 1),
        highContrastDark: NSColor(srgbRed: 1, green: 0.82, blue: 0.5, alpha: 1))
    static let red = DesignTones(
        light: MenuBarGlyphPalette.Tones.light.red, dark: MenuBarGlyphPalette.Tones.dark.red,
        highContrastLight: NSColor(srgbRed: 0.58, green: 0.1, blue: 0.02, alpha: 1),
        highContrastDark: NSColor(srgbRed: 1, green: 0.68, blue: 0.6, alpha: 1))
    static let blue = DesignTones(
        light: NSColor(srgbRed: 0.23, green: 0.36, blue: 0.86, alpha: 1), dark: NSColor(srgbRed: 0.48, green: 0.64, blue: 1.0, alpha: 1),
        highContrastLight: NSColor(srgbRed: 0.1, green: 0.2, blue: 0.62, alpha: 1),
        highContrastDark: NSColor(srgbRed: 0.7, green: 0.8, blue: 1, alpha: 1))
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

extension NSTextField {
    static func label(_ text: String, _ style: NSFont.TextStyle, color: NSColor = .labelColor) -> NSTextField {
        let label = NSTextField(labelWithString: text)
        label.styleAsLabel(style, color: color)
        return label
    }

    static func label(_ text: String, _ style: NSFont.TextStyle, color: NSColor = .labelColor, key: String) -> NSTextField {
        let label = ElementLabel(labelWithString: text)
        label.styleAsLabel(style, color: color)
        label.elementKey = key
        return label
    }

    func styleAsLabel(_ style: NSFont.TextStyle, color: NSColor) {
        font = .preferredFont(forTextStyle: style)
        textColor = color
        lineBreakMode = .byTruncatingTail
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    }
}

extension NSColor {
    /// The quaternary tone the design fills cards with, at `opacity` of its own: the quaternary label colour, as
    /// SwiftUI's quaternary style is.
    static func quaternaryFill(_ opacity: CGFloat) -> NSColor {
        scaled(.quaternaryLabelColor, opacity)
    }

    /// The secondary tone the design highlights with, at `opacity` of its own, as SwiftUI's secondary style is.
    static func secondaryFill(_ opacity: CGFloat) -> NSColor {
        scaled(.secondaryLabelColor, opacity)
    }

    /// `color` as the appearance resolves it, its own alpha scaled by `opacity`; setting the alpha of a system colour
    /// directly replaces it instead. A vibrant appearance's colours are opaque greys made to be blended, so drawn as
    /// they are they barely show; the plain appearance's are resolved instead.
    static func scaled(_ color: NSColor, _ opacity: CGFloat) -> NSColor {
        NSColor(name: nil) { appearance in
            var resolved = NSColor.clear
            appearance.withoutVibrancy.performAsCurrentDrawingAppearance {
                resolved = color.usingColorSpace(.sRGB) ?? .clear
            }
            return resolved.withAlphaComponent(resolved.alphaComponent * opacity)
        }
    }
}

extension NSAppearance {
    fileprivate var withoutVibrancy: NSAppearance {
        let plain: [NSAppearance.Name: NSAppearance.Name] = [
            .vibrantDark: .darkAqua, .vibrantLight: .aqua,
            .accessibilityHighContrastVibrantDark: .accessibilityHighContrastDarkAqua,
            .accessibilityHighContrastVibrantLight: .accessibilityHighContrastAqua,
        ]
        return plain[name].flatMap(NSAppearance.init(named:)) ?? self
    }
}

extension NSView {
    func addPinned(_ subview: NSView, insets: NSEdgeInsets = NSEdgeInsets()) {
        subview.translatesAutoresizingMaskIntoConstraints = false
        addSubview(subview)
        NSLayoutConstraint.activate([
            subview.leadingAnchor.constraint(equalTo: leadingAnchor, constant: insets.left),
            subview.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -insets.right),
            subview.topAnchor.constraint(equalTo: topAnchor, constant: insets.top),
            subview.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -insets.bottom),
        ])
    }
}
