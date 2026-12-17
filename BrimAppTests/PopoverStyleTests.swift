import AppKit
import Testing

@testable import BrimApp

@MainActor
struct PopoverStyleTests {
    @Test("A fill resolves in the popover's vibrant appearances as in their plain ones, so cards and tracks show there as in a window")
    func fillsIgnoreVibrancy() throws {
        for (vibrant, plain) in [(NSAppearance.Name.vibrantDark, NSAppearance.Name.darkAqua), (.vibrantLight, .aqua)] {
            for fill in [NSColor.quaternaryFill(0.5), .secondaryFill(0.3)] {
                #expect(try components(of: fill, in: vibrant) == components(of: fill, in: plain))
            }
        }
    }

    @Test("Under Increase Contrast amber, red and blue reach 7:1 against the window's background, light and dark")
    func highContrastAccents() throws {
        for (appearance, isDark) in [(NSAppearance.Name.aqua, false), (.darkAqua, true)] {
            let background = try components(of: .windowBackgroundColor, in: appearance)
            for (tones, label) in [(DesignTones.amber, "amber"), (.red, "red"), (.blue, "blue")] {
                let ratio = contrast(try components(of: tones.color(isDark: isDark, increasesContrast: true), in: appearance), background)
                #expect(ratio >= 7, "\(label) in \(appearance.rawValue): \(ratio)")
            }
        }
    }

    @Test("Without Increase Contrast the accents keep the design's tones, light and dark") func designAccents() throws {
        #expect(try components(of: .brimAmber, in: .aqua) == components(of: MenuBarGlyphPalette.Tones.light.amber, in: .aqua))
        #expect(try components(of: .brimRed, in: .darkAqua) == components(of: MenuBarGlyphPalette.Tones.dark.red, in: .darkAqua))
        #expect(DesignTones.blue.color(isDark: true, increasesContrast: false) == DesignTones.blue.dark)
    }

    @Test("A design colour takes its high-contrast tone as it's drawn while Increase Contrast is on") func drawnUnderIncreaseContrast() throws {
        let red = NSColor.designColor(.red, increasesContrast: { true })

        #expect(try components(of: red, in: .aqua) == components(of: try #require(DesignTones.red.highContrastLight), in: .aqua))
        #expect(try components(of: red, in: .darkAqua) == components(of: try #require(DesignTones.red.highContrastDark), in: .darkAqua))
    }

    /// The WCAG contrast ratio of two sRGB colours.
    private func contrast(_ a: [CGFloat], _ b: [CGFloat]) -> Double {
        func luminance(_ c: [CGFloat]) -> Double {
            let linear = c.prefix(3).map { v -> Double in
                let v = Double(v)
                return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
        }
        let (x, y) = (luminance(a), luminance(b))
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    private func components(of color: NSColor, in name: NSAppearance.Name) throws -> [CGFloat] {
        var resolved: NSColor?
        try #require(NSAppearance(named: name)).performAsCurrentDrawingAppearance { resolved = color.usingColorSpace(.sRGB) }
        let sRGB = try #require(resolved)
        return [sRGB.redComponent, sRGB.greenComponent, sRGB.blueComponent, sRGB.alphaComponent]
    }
}
