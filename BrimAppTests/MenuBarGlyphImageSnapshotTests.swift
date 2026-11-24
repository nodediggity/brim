@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

final class MenuBarGlyphImageSnapshotTests: XCTestCase {
    func test_templateStates() {
        assert(glyph: makeGlyph([]), named: "1-idle")
        assert(glyph: makeGlyph([ok]), named: "2-ok")
        assert(glyph: makeGlyph([warning], isPaused: true), named: "6-paused")
        assert(glyph: makeGlyph([unknown]), named: "9-unknown")
    }

    func test_colourStates() {
        assert(glyph: makeGlyph([warning]), named: "3-warning")
        assert(glyph: makeGlyph([critical]), named: "4-critical")
        assert(glyph: makeGlyph([exceeded]), named: "5-exceeded")
        assert(glyph: makeGlyph([warning, critical93]), named: "8-several")
    }

    func test_sourceProblem_cutsARingIntoThePaneOrTheFullCapsule() {
        assert(glyph: makeGlyph([ok], sourceProblem: true), named: "7-source-problem")
        assert(glyph: makeGlyph([exceeded], sourceProblem: true), named: "10-exceeded-source-problem")
        assert(glyph: makeGlyph([], sourceProblem: true), named: "11-idle-source-problem")
        assert(glyph: makeGlyph([critical], sourceProblem: true), named: "12-critical-source-problem")
    }

    func test_image_takesItsTonesFromTheAppearanceItIsDrawnIn() {
        let image = MenuBarGlyphImage.make(makeGlyph([warning]))

        let inLight = snapshot(size: image.size, appearance: light) { image.draw(in: $0) }
        let inDark = snapshot(size: image.size, appearance: dark) { image.draw(in: $0) }

        XCTAssertNotEqual(inLight, inDark, "Expected the same image to draw in a dark menu bar's tones once the appearance changes")
    }

    // MARK: - Helpers

    /// Token counts of a 4096-token context under the default budget, filling 38 %, 64 %, 91 %, 93 % and over.
    private let unknown: Int? = nil, ok: Int? = 1556, warning: Int? = 2621, critical: Int? = 3727, critical93: Int? = 3809
    private let exceeded: Int? = 5000
    private let light = NSAppearance(named: .aqua)!, dark = NSAppearance(named: .darkAqua)!

    private func makeGlyph(_ tokens: [Int?], isPaused: Bool = false, sourceProblem: Bool = false) -> MenuBarGlyph {
        MenuBarGlyph(sessions: tokens.map(makeSession), budget: .default, isPaused: isPaused, sourceProblem: sourceProblem)
    }

    private func record(glyph: MenuBarGlyph, named name: String, file: StaticString = #filePath, line: UInt = #line) {
        for (scheme, appearance) in [("light", light), ("dark", dark)] {
            record(snapshot: menuBarSnapshot(of: glyph, in: appearance), named: "menu-bar-glyph-\(scheme)-\(name)", file: file, line: line)
        }
    }

    private func assert(glyph: MenuBarGlyph, named name: String, file: StaticString = #filePath, line: UInt = #line) {
        for (scheme, appearance) in [("light", light), ("dark", dark)] {
            assert(snapshot: menuBarSnapshot(of: glyph, in: appearance), named: "menu-bar-glyph-\(scheme)-\(name)", file: file, line: line)
        }
    }

    /// The glyph on a menu-bar-like background, a template tinted in the scheme's neutral tone as the menu bar would.
    private func menuBarSnapshot(of glyph: MenuBarGlyph, in appearance: NSAppearance) -> Data {
        let image = MenuBarGlyphImage.make(glyph)
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let size = NSSize(width: ceil(image.size.width) + 16, height: 24)
        return snapshot(size: size, appearance: appearance) { bounds in
            NSColor(white: isDark ? 0.11 : 0.89, alpha: 1).setFill()
            bounds.fill()
            let shown = image.isTemplate ? tinted(image, MenuBarGlyphPalette(isTemplate: false, appearance: appearance).color(for: .neutral)) : image
            shown.draw(in: NSRect(x: 8, y: (bounds.height - image.size.height) / 2, width: image.size.width, height: image.size.height))
        }
    }

    private func tinted(_ image: NSImage, _ color: NSColor) -> NSImage {
        NSImage(size: image.size, flipped: false) { rect in
            image.draw(in: rect)
            color.setFill()
            rect.fill(using: .sourceIn)
            return true
        }
    }
}
