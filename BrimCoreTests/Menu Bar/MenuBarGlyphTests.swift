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

    func test_fill_isFullOnceTheLatestSessionHasExceeded_whateverItsLastMeasurement() {
        let overflowed = makeSession(tokens: 1024, overflow: .init(timestamp: 0))

        XCTAssertEqual(makeSUT(sessions: [overflowed, makeSession(tokens: ok)]).fill, 1)
        XCTAssertEqual(makeSUT(sessions: [makeSession(tokens: 1024), overflowed]).fill, 0.25)
    }

    func test_sourceProblem_isCarried() {
        XCTAssertTrue(makeSUT(sessions: [], sourceProblem: true).sourceProblem)
        XCTAssertFalse(makeSUT(sessions: []).sourceProblem)
    }

    func test_accessibilityLabel_withoutSessions_namesBrim() {
        XCTAssertEqual(makeSUT(sessions: []).accessibilityLabel, "Brim, no active session.")
    }

    func test_accessibilityLabel_describesTheSessionsAmountAndAWarningOrCriticalLevel() {
        XCTAssertEqual(label(makeSession("Notes", tokens: 1556)), "Notes, 38% of context used.")
        XCTAssertEqual(label(makeSession("Notes", tokens: 2621)), "Notes, 64% of context used, warning.")
        XCTAssertEqual(label(makeSession("Notes", tokens: 3809)), "Notes, 93% of context used, critical.")
        XCTAssertEqual(label(makeSession("Notes", tokens: 3000, overflow: .init(timestamp: 0))), "Notes, context full.")
        XCTAssertEqual(label(makeSession("Notes", tokens: nil)), "Notes, context use unknown.")
    }

    func test_accessibilityLabel_withSeveralSessions_describesTheTwoRowsLatestFirst() {
        let sut = makeSUT(sessions: [
            makeSession("Recipe Remix", tokens: 2621), makeSession("Notes", tokens: 3809),
        ])

        XCTAssertEqual(sut.accessibilityLabel, "Recipe Remix, 64% of context used, warning; Notes, 93% of context used, critical.")
    }

    func test_accessibilityLabel_endsWithPauseThenASourceProblem() {
        let session = makeSession("Notes", tokens: 2621)

        XCTAssertEqual(
            makeSUT(sessions: [session], isPaused: true).accessibilityLabel,
            "Notes, 64% of context used, warning, paused.")
        XCTAssertEqual(
            makeSUT(sessions: [session], sourceProblem: true).accessibilityLabel,
            "Notes, 64% of context used, warning, a source has a problem.")
        XCTAssertEqual(
            makeSUT(sessions: [], isPaused: true, sourceProblem: true).accessibilityLabel,
            "Brim, no active session, paused, a source has a problem.")
    }

    func test_moreSessions_countsTheShownSessionsWithoutARow() {
        let sessions = (1...4).map { _ in makeSession(tokens: ok) }

        XCTAssertEqual(makeSUT(sessions: []).moreSessions, 0)
        XCTAssertEqual(makeSUT(sessions: Array(sessions.prefix(1))).moreSessions, 0)
        XCTAssertEqual(makeSUT(sessions: Array(sessions.prefix(2))).moreSessions, 0)
        XCTAssertEqual(makeSUT(sessions: Array(sessions.prefix(3))).moreSessions, 1)
        XCTAssertEqual(makeSUT(sessions: sessions).moreSessions, 2)
        XCTAssertEqual(makeSUT(sessions: Array(sessions.prefix(2)), isPaused: true).moreSessions, 1)
    }

    func test_accessibilityLabel_endsItsSessionsWithHowManyMoreThereAre() {
        let notes = makeSession("Notes", tokens: 2621), remix = makeSession("Recipe Remix", tokens: 1556)

        XCTAssertEqual(
            makeSUT(sessions: [notes, remix, remix]).accessibilityLabel,
            "Notes, 64% of context used, warning; Recipe Remix, 38% of context used; and 1 more session.")
        XCTAssertEqual(
            makeSUT(sessions: [notes, remix, remix, remix], sourceProblem: true).accessibilityLabel,
            "Notes, 64% of context used, warning; Recipe Remix, 38% of context used; and 2 more sessions, a source has a problem.")
        XCTAssertEqual(
            makeSUT(sessions: [notes, remix], isPaused: true).accessibilityLabel,
            "Notes, 64% of context used, warning; and 1 more session, paused.")
    }

    // MARK: - Helpers

    /// Under the default budget, of a 4096-token context.
    private let ok = 1000, warning = 2600, critical = 3600, exceeded = 5000

    private func makeSUT(sessions: [Session], isPaused: Bool = false, sourceProblem: Bool = false) -> MenuBarGlyph {
        MenuBarGlyph(sessions: sessions, budget: .default, isPaused: isPaused, sourceProblem: sourceProblem)
    }

    private func makeSession(_ process: String? = nil, tokens: Int?, overflow: Session.Overflow? = nil) -> Session {
        var session = makeMeasuredSession(tokens: tokens, overflow: overflow)
        session.process = process
        return session
    }

    private func label(_ session: Session) -> String {
        makeSUT(sessions: [session]).accessibilityLabel
    }
}
