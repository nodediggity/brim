import BrimCore
import XCTest

final class MenuBarGlyphTests: XCTestCase {
    func test_style_withoutSessions_isIdleElsePausedWhenPaused() {
        XCTAssertEqual(makeSUT(sessions: []).style, .idle)
        XCTAssertEqual(makeSUT(sessions: [], isPaused: true).style, .paused)
    }

    func test_style_whenPaused_isPausedWhateverTheSessions() {
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: exceeded)], isPaused: true).style, .paused)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: ok), makeSession(tokens: ok)], isPaused: true).style, .paused)
    }

    func test_style_withMoreThanOneSession_isSeveral() {
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: critical), makeSession(tokens: ok)]).style, .several)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: ok), makeSession(tokens: ok), makeSession(tokens: ok)]).style, .several)
    }

    func test_style_withOneSession_followsItsLevel_unknownShowingAsOK() {
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: nil)]).style, .ok)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: ok)]).style, .ok)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: warning)]).style, .warning)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: critical)]).style, .critical)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: exceeded)]).style, .exceeded)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: ok, overflow: .init(timestamp: 0))]).style, .exceeded)
    }

    func test_rows_areNoneWithoutSessions_theLatestTwo_andOnlyTheLatestWhenPaused() {
        let latest = makeSession(tokens: critical), older = makeSession(tokens: ok), oldest = makeSession(tokens: warning)

        XCTAssertEqual(makeSUT(sessions: []).rows, [])
        XCTAssertEqual(makeSUT(sessions: [], isPaused: true).rows, [])
        XCTAssertEqual(makeSUT(sessions: [latest]).rows.map(\.level), [.critical])
        XCTAssertEqual(makeSUT(sessions: [latest, older, oldest]).rows.map(\.level), [.critical, .ok])
        XCTAssertEqual(makeSUT(sessions: [latest, older], isPaused: true).rows.map(\.level), [.critical])
    }

    func test_rowText_isTheFillAsARoundedPercentage_aDashWhenUnknown_andFullOnceExceeded() {
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: 1556)]).rows, [.init(text: "38%", level: .ok)])
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: 1535)]).rows, [.init(text: "37%", level: .ok)])
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: nil)]).rows, [.init(text: "—", level: .unknown)])
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: exceeded)]).rows, [.init(text: "Full", level: .exceeded)])
        XCTAssertEqual(
            makeSUT(sessions: [makeSession(tokens: ok, overflow: .init(timestamp: 0))]).rows,
            [.init(text: "Full", level: .exceeded)])
    }

    func test_fill_isTheLatestSessionsClampedToZeroThroughOne_andNoneWhenUnknown() {
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: 1024), makeSession(tokens: critical)]).fill, 0.25)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: 1024)], isPaused: true).fill, 0.25)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: exceeded)]).fill, 1)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: -10)]).fill, 0)
        XCTAssertNil(makeSUT(sessions: [makeSession(tokens: nil)]).fill)
        XCTAssertNil(makeSUT(sessions: []).fill)
    }

    func test_sourceProblem_isCarried() {
        XCTAssertTrue(makeSUT(sessions: [], sourceProblem: true).sourceProblem)
        XCTAssertFalse(makeSUT(sessions: []).sourceProblem)
    }

    // MARK: - Helpers

    /// Under the default budget, of a 4096-token context.
    private let ok = 1000, warning = 2600, critical = 3600, exceeded = 5000

    private func makeSUT(sessions: [Session], isPaused: Bool = false, sourceProblem: Bool = false) -> MenuBarGlyph {
        MenuBarGlyph(sessions: sessions, budget: .default, isPaused: isPaused, sourceProblem: sourceProblem)
    }

    private func makeSession(tokens: Int?, overflow: Session.Overflow? = nil) -> Session {
        makeMeasuredSession(tokens: tokens, overflow: overflow)
    }
}
