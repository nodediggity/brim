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
