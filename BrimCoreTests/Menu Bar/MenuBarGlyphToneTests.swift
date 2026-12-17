import BrimCore
import Foundation
import XCTest

final class MenuBarGlyphToneTests: XCTestCase {
    func test_isTemplate_whenEveryPartIsNeutral() {
        XCTAssertTrue(makeSUT([]).isTemplate)
        XCTAssertTrue(makeSUT([ok]).isTemplate)
        XCTAssertTrue(makeSUT([unknown]).isTemplate)
        XCTAssertTrue(makeSUT([], isPaused: true).isTemplate)
        XCTAssertTrue(makeSUT([critical], isPaused: true).isTemplate)
        XCTAssertTrue(makeSUT([ok, unknown]).isTemplate)
    }

    func test_isNotTemplate_whenAnyPartIsAmberOrRed() {
        XCTAssertFalse(makeSUT([warning]).isTemplate)
        XCTAssertFalse(makeSUT([critical]).isTemplate)
        XCTAssertFalse(makeSUT([exceeded]).isTemplate)
        XCTAssertFalse(makeSUT([ok, warning]).isTemplate)
        XCTAssertFalse(makeSUT([exceeded, ok]).isTemplate)
    }

    func test_tone_ofThePaneAndCapsule_followsTheLatestSession_neutralWhenIdleOrPaused() {
        XCTAssertEqual(makeSUT([]).tone, .neutral)
        XCTAssertEqual(makeSUT([ok]).tone, .neutral)
        XCTAssertEqual(makeSUT([warning]).tone, .amber)
        XCTAssertEqual(makeSUT([critical]).tone, .red)
        XCTAssertEqual(makeSUT([exceeded]).tone, .red)
        XCTAssertEqual(makeSUT([critical], isPaused: true).tone, .neutral)
        XCTAssertEqual(makeSUT([exceeded, ok]).tone, .red)
        XCTAssertEqual(makeSUT([warning, critical]).tone, .amber)
        XCTAssertEqual(makeSUT([ok, exceeded]).tone, .neutral)
    }

    func test_toneForRow_followsThePane_onRedWhenExceeded() {
        XCTAssertEqual(rowTones(makeSUT([unknown])), [.neutral])
        XCTAssertEqual(rowTones(makeSUT([ok])), [.neutral])
        XCTAssertEqual(rowTones(makeSUT([warning])), [.amber])
        XCTAssertEqual(rowTones(makeSUT([critical])), [.red])
        XCTAssertEqual(rowTones(makeSUT([exceeded])), [.onRed])
        XCTAssertEqual(rowTones(makeSUT([critical], isPaused: true)), [.neutral])
    }

    func test_toneForRow_whenSeveral_followsEachRowsLevel() {
        XCTAssertEqual(rowTones(makeSUT([unknown, ok])), [.neutral, .neutral])
        XCTAssertEqual(rowTones(makeSUT([warning, critical])), [.amber, .red])
        XCTAssertEqual(rowTones(makeSUT([exceeded, warning])), [.red, .amber])
    }

    func test_isDimmed_whenIdleOrPaused() {
        XCTAssertTrue(makeSUT([]).isDimmed)
        XCTAssertTrue(makeSUT([ok], isPaused: true).isDimmed)
        XCTAssertFalse(makeSUT([ok]).isDimmed)
        XCTAssertFalse(makeSUT([critical]).isDimmed)
        XCTAssertFalse(makeSUT([exceeded]).isDimmed)
        XCTAssertFalse(makeSUT([ok, ok]).isDimmed)
    }

    // MARK: - Helpers

    /// Token counts under the default budget, of a 4096-token context.
    private let unknown: Int? = nil, ok: Int? = 1000, warning: Int? = 2600, critical: Int? = 3600, exceeded: Int? = 5000

    private func makeSUT(_ tokens: [Int?], isPaused: Bool = false) -> MenuBarGlyph {
        MenuBarPresenter.map(
            sessions: tokens.map { makeMeasuredSession(tokens: $0) }, budget: .default, isPaused: isPaused, sourceProblem: false,
            locale: Locale(identifier: "en_GB"))
    }

    private func rowTones(_ glyph: MenuBarGlyph) -> [MenuBarGlyph.Tone] {
        glyph.rows.map(glyph.tone(for:))
    }
}
