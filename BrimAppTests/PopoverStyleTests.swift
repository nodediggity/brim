import AppKit
import XCTest

@testable import BrimApp

@MainActor
final class PopoverStyleTests: XCTestCase {
    func test_fill_resolvesInTheVibrantAppearancesAsInTheirPlainOnesSoCardsAndTracksShowAsInAWindow() throws {
        for (vibrant, plain) in [(NSAppearance.Name.vibrantDark, NSAppearance.Name.darkAqua), (.vibrantLight, .aqua)] {
            for fill in [NSColor.quaternaryFill(0.5), .secondaryFill(0.3)] {
                XCTAssertEqual(try components(of: fill, in: vibrant), try components(of: fill, in: plain), "\(fill) in \(vibrant.rawValue)")
            }
        }
    }

    func test_accents_underIncreaseContrastReach7To1AgainstTheWindowBackgroundLightAndDark() throws {
        for (appearance, isDark) in [(NSAppearance.Name.aqua, false), (.darkAqua, true)] {
            let background = try components(of: .windowBackgroundColor, in: appearance)
            for (tones, label) in [(DesignTones.amber, "amber"), (.red, "red"), (.blue, "blue")] {
                let ratio = contrast(try components(of: tones.color(isDark: isDark, increasesContrast: true), in: appearance), background)
                XCTAssertGreaterThanOrEqual(ratio, 7, "\(label) in \(appearance.rawValue): \(ratio)")
            }
        }
    }

    func test_accents_withoutIncreaseContrastKeepTheDesignsTonesLightAndDark() throws {
        XCTAssertEqual(try components(of: .brimAmber, in: .aqua), try components(of: MenuBarGlyphPalette.Tones.light.amber, in: .aqua))
        XCTAssertEqual(try components(of: .brimRed, in: .darkAqua), try components(of: MenuBarGlyphPalette.Tones.dark.red, in: .darkAqua))
        XCTAssertEqual(DesignTones.blue.color(isDark: true, increasesContrast: false), DesignTones.blue.dark)
    }

    func test_designColor_takesItsHighContrastToneAsItsDrawnWhileIncreaseContrastIsOn() throws {
        let red = NSColor.designColor(.red, increasesContrast: { true })

        XCTAssertEqual(try components(of: red, in: .aqua), try components(of: try XCTUnwrap(DesignTones.red.highContrastLight), in: .aqua))
        XCTAssertEqual(try components(of: red, in: .darkAqua), try components(of: try XCTUnwrap(DesignTones.red.highContrastDark), in: .darkAqua))
    }

    // MARK: - Helpers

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
        try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance { resolved = color.usingColorSpace(.sRGB) }
        let sRGB = try XCTUnwrap(resolved)
        return [sRGB.redComponent, sRGB.greenComponent, sRGB.blueComponent, sRGB.alphaComponent]
    }
}
