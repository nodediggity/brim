import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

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
        assert(glyph: makeGlyph([exceeded, ok]), named: "13-several-exceeded")
    }

    func test_sourceProblem_cutsARingIntoThePaneOrTheFullCapsule() {
        assert(glyph: makeGlyph([ok], sourceProblem: true), named: "7-source-problem")
        assert(glyph: makeGlyph([exceeded], sourceProblem: true), named: "10-exceeded-source-problem")
        assert(glyph: makeGlyph([], sourceProblem: true), named: "11-idle-source-problem")
        assert(glyph: makeGlyph([critical], sourceProblem: true), named: "12-critical-source-problem")
    }

    func test_image_takesItsTonesFromTheAppearanceItIsDrawnIn() {
        let image = MenuBarGlyphImage.make(makeGlyph([warning]))

        let inLight = snapshot(size: image.size, appearance: .light) { image.draw(in: $0) }
        let inDark = snapshot(size: image.size, appearance: .dark) { image.draw(in: $0) }

        XCTAssertNotEqual(inLight, inDark, "Expected the same image to draw in a dark menu bar's tones once the appearance changes")
    }

    // MARK: - Helpers

    /// Token counts of a 4096-token context under the default budget, filling 38 %, 64 %, 91 %, 93 % and over.
    private let unknown: Int? = nil, ok: Int? = 1556, warning: Int? = 2621, critical: Int? = 3727, critical93: Int? = 3809
    private let exceeded: Int? = 5000

    private func makeGlyph(_ tokens: [Int?], isPaused: Bool = false, sourceProblem: Bool = false) -> MenuBarGlyph {
        MenuBarPresenter.map(
            sessions: tokens.map(makeSession), budget: .default, isPaused: isPaused, sourceProblem: sourceProblem, locale: Locale(identifier: "en_GB")
        )
    }

    /// Compares the glyph's light and dark snapshots with the stored ones, or records them when `record` is set.
    private func assert(
        glyph: MenuBarGlyph, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) {
        for (scheme, appearance) in [("light", NSAppearance.light), ("dark", .dark)] {
            let snapshot = menuBarSnapshot(of: glyph, in: appearance)
            let name = "menu-bar-glyph-\(scheme)-\(name)"
            if record {
                self.record(snapshot: snapshot, named: name, file: file, line: line)
            } else {
                assert(snapshot: snapshot, named: name, file: file, line: line)
            }
        }
    }

    /// The glyph on a menu-bar-like background, a template tinted in the scheme's neutral tone as the menu bar would.
    private func menuBarSnapshot(of glyph: MenuBarGlyph, in appearance: NSAppearance) -> Data {
        let image = MenuBarGlyphImage.make(glyph)
        let size = NSSize(width: ceil(image.size.width) + 16, height: 24)
        return snapshot(size: size, appearance: appearance) { bounds in
            NSColor(white: appearance.isDark ? 0.11 : 0.89, alpha: 1).setFill()
            bounds.fill()
            let shown = image.isTemplate ? image.tinted(MenuBarGlyphPalette(isTemplate: false, appearance: appearance).color(for: .neutral)) : image
            shown.draw(in: NSRect(x: 8, y: (bounds.height - image.size.height) / 2, width: image.size.width, height: image.size.height))
        }
    }
}
