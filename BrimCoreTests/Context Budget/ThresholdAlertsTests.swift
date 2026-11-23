import XCTest
import BrimCore

final class ThresholdAlertsTests: XCTestCase {
    func test_check_alertsNothingBelowCritical() {
        var sut = ThresholdAlerts()

        XCTAssertNil(sut.check(makeSession(tokens: 2000), budget: .default), "ok")
        XCTAssertNil(sut.check(makeSession(tokens: 2700), budget: .default), "warning")
    }

    func test_check_alertsCriticalOnceWithTheFillMeasurementAndContextSize() {
        var sut = ThresholdAlerts()
        let critical = makeSession(tokens: 3600)

        XCTAssertEqual(sut.check(critical, budget: .default), ThresholdAlerts.Alert(
            session: key, kind: .critical, fill: 3600.0 / 4096, context: critical.context, contextSize: 4096, needed: nil))
        XCTAssertNil(sut.check(makeSession(tokens: 3700), budget: .default), "still critical")
    }

    func test_check_alertsExceededAfterCriticalWithTheNeededCountOnce() {
        var sut = ThresholdAlerts()
        _ = sut.check(makeSession(tokens: 3600), budget: .default)
        let overflowed = makeSession(tokens: 3700, overflow: Session.Overflow(tokenCount: 4308, contextSize: 4096, timestamp: 1))

        XCTAssertEqual(sut.check(overflowed, budget: .default), ThresholdAlerts.Alert(
            session: key, kind: .exceeded, fill: 3700.0 / 4096, context: overflowed.context, contextSize: 4096, needed: 4308))
        XCTAssertNil(sut.check(overflowed, budget: .default), "a repeat check")
    }

    func test_check_alertsOnlyExceededWhenTheSessionGoesStraightPastCritical() {
        var sut = ThresholdAlerts()
        _ = sut.check(makeSession(tokens: 2000), budget: .default)

        let overflowed = makeSession(tokens: 2000, overflow: Session.Overflow(timestamp: 1))
        XCTAssertEqual(sut.check(overflowed, budget: .default)?.kind, .exceeded)
        XCTAssertNil(sut.check(makeSession(tokens: 3700, overflow: Session.Overflow(timestamp: 1)), budget: .default))
    }

    func test_check_alertsExceededPastTheContextSizeWithoutAnOverflowAndNoNeededCount() {
        var sut = ThresholdAlerts()

        let alert = sut.check(makeSession(tokens: 4097), budget: .default)

        XCTAssertEqual(alert?.kind, .exceeded)
        XCTAssertNil(alert?.needed)
    }

    func test_check_takesTheOverflowsContextSizeElseTheSessions() {
        var first = ThresholdAlerts()
        let overflowSize = makeSession(tokens: nil, contextSize: nil, overflow: Session.Overflow(contextSize: 4096, timestamp: 1))
        XCTAssertEqual(first.check(overflowSize, budget: .default)?.contextSize, 4096)

        var second = ThresholdAlerts()
        let sessionSize = makeSession(tokens: 100, contextSize: 2048, overflow: Session.Overflow(timestamp: 1))
        XCTAssertEqual(second.check(sessionSize, budget: .default)?.contextSize, 2048)
    }

    func test_check_staysQuietWhenALevelFallsAndRisesAgain() {
        var sut = ThresholdAlerts()
        _ = sut.check(makeSession(tokens: 3600), budget: .default)

        XCTAssertNil(sut.check(makeSession(tokens: 2000), budget: .default))
        XCTAssertNil(sut.check(makeSession(tokens: 3600), budget: .default))
    }

    func test_check_alertsEachSessionOnItsOwn() {
        let other = Session.Key(pid: 100, session: "100-2")
        var sut = ThresholdAlerts()

        XCTAssertEqual(sut.check(makeSession(tokens: 3600), budget: .default)?.kind, .critical)
        XCTAssertEqual(sut.check(makeSession(other, tokens: 3600), budget: .default)?.kind, .critical)
    }

    func test_acknowledge_silencesWhatTheSessionHasReachedButNotWhatItReachesLater() {
        var sut = ThresholdAlerts()
        sut.acknowledge(makeSession(tokens: 3600), budget: .default)

        XCTAssertNil(sut.check(makeSession(tokens: 3600), budget: .default))
        XCTAssertEqual(sut.check(makeSession(tokens: 3600, overflow: Session.Overflow(timestamp: 1)), budget: .default)?.kind, .exceeded)
    }

    func test_acknowledge_ofASessionBelowCriticalLeavesItsAlertsDue() {
        var sut = ThresholdAlerts()
        sut.acknowledge(makeSession(tokens: 2700), budget: .default)

        XCTAssertEqual(sut.check(makeSession(tokens: 3600), budget: .default)?.kind, .critical)
    }

    func test_check_countsTheKindsAMergedKeyReachedAsTheSessions() {
        let logKey = Session.Key(pid: 100, session: "LOG-S1")
        var sut = ThresholdAlerts()
        XCTAssertEqual(sut.check(makeSession(logKey, tokens: 3600), budget: .default)?.kind, .critical)

        XCTAssertNil(sut.check(makeSession(tokens: 3600), mergedKeys: [logKey], budget: .default))
    }

    func test_check_movesAMergedKeysKindsToTheSession() {
        let logKey = Session.Key(pid: 100, session: "LOG-S1")
        var sut = ThresholdAlerts()
        _ = sut.check(makeSession(logKey, tokens: 3600), budget: .default)
        _ = sut.check(makeSession(tokens: 2000), mergedKeys: [logKey], budget: .default)

        XCTAssertNil(sut.check(makeSession(tokens: 3600), budget: .default), "the session holds them")
        XCTAssertEqual(sut.check(makeSession(logKey, tokens: 3600), budget: .default)?.kind, .critical, "the merged key no longer does")
    }

    func test_retain_forgetsTheOtherSessionsAndKeepsTheGivenOnes() {
        let other = Session.Key(pid: 100, session: "100-2")
        var sut = ThresholdAlerts()
        _ = sut.check(makeSession(tokens: 3600), budget: .default)
        _ = sut.check(makeSession(other, tokens: 3600), budget: .default)

        sut.retain(only: [key])

        XCTAssertNil(sut.check(makeSession(tokens: 3600), budget: .default), "kept")
        XCTAssertEqual(sut.check(makeSession(other, tokens: 3600), budget: .default)?.kind, .critical, "forgotten")
    }

    // MARK: - Helpers

    private let key = Session.Key(pid: 100, session: "100-1")

    private func makeSession(_ key: Session.Key? = nil, tokens: Int?, contextSize: Int? = 4096, overflow: Session.Overflow? = nil) -> Session {
        Session(
            key: key ?? self.key,
            contextSize: contextSize,
            isImplicit: false,
            startedAt: 0,
            lastActivity: 0,
            context: tokens.map { Session.Context(tokens: $0, exactness: .counted, basis: .transcript, timestamp: 0) },
            overflow: overflow)
    }
}
