@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

final class MenuBarGlyphPaletteTests: XCTestCase {
    func test_colours_forALightMenuBar() {
        let sut = MenuBarGlyphPalette(isTemplate: false, appearance: light)

        assertColor(sut.color(for: .neutral), is: (0.12, 0.12, 0.12))
        assertColor(sut.color(for: .amber), is: (0.72, 0.41, 0.04))
        assertColor(sut.color(for: .red), is: (0.80, 0.24, 0.07))
        assertColor(sut.color(for: .onRed), is: (1, 1, 1))
    }

    func test_colours_forADarkMenuBar() {
        let sut = MenuBarGlyphPalette(isTemplate: false, appearance: dark)

        assertColor(sut.color(for: .neutral), is: (1, 1, 1))
        assertColor(sut.color(for: .amber), is: (1.0, 0.70, 0.24))
        assertColor(sut.color(for: .red), is: (1.0, 0.44, 0.31))
        assertColor(sut.color(for: .onRed), is: (0.1, 0.1, 0.1))
    }

    func test_colours_forATemplate_areBlackWhateverTheMenuBar() {
        for appearance in [light, dark] {
            let sut = MenuBarGlyphPalette(isTemplate: true, appearance: appearance)

            for tone in [MenuBarGlyph.Tone.neutral, .amber, .red, .onRed] {
                assertColor(sut.color(for: tone), is: (0, 0, 0), "\(tone) in \(appearance.name.rawValue)")
            }
        }
    }

    // MARK: - Helpers

    private let light = NSAppearance(named: .aqua)!, dark = NSAppearance(named: .darkAqua)!

    private func assertColor(
        _ color: NSColor, is expected: (red: CGFloat, green: CGFloat, blue: CGFloat), _ message: String = "",
        file: StaticString = #filePath, line: UInt = #line
    ) {
        guard let srgb = color.usingColorSpace(.sRGB) else {
            return XCTFail("Expected an sRGB colour, got \(color). \(message)", file: file, line: line)
        }
        XCTAssertEqual(srgb.redComponent, expected.red, accuracy: 0.001, message, file: file, line: line)
        XCTAssertEqual(srgb.greenComponent, expected.green, accuracy: 0.001, message, file: file, line: line)
        XCTAssertEqual(srgb.blueComponent, expected.blue, accuracy: 0.001, message, file: file, line: line)
        XCTAssertEqual(srgb.alphaComponent, 1, message, file: file, line: line)
    }
}
