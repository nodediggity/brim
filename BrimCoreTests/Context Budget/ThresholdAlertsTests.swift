import BrimCore
import XCTest

final class ThresholdAlertsTests: XCTestCase {
    func test_check_alertsNothingBelowCritical() {
        var sut = ThresholdAlerts()

        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 2000), budget: .default), "ok")
        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 2700), budget: .default), "warning")
    }

    func test_check_alertsCriticalOnceWithTheFillMeasurementAndContextSize() {
        var sut = ThresholdAlerts()
        let critical = makeMeasuredSession(tokens: 3600)

        XCTAssertEqual(
            sut.check(critical, budget: .default),
            ThresholdAlerts.Alert(
                session: key, kind: .critical, contextMeasurement: critical.contextMeasurement, contextSize: 4096, needed: nil))
        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 3700), budget: .default), "still critical")
    }

    func test_check_alertsExceededAfterCriticalWithTheNeededCountOnce() {
        var sut = ThresholdAlerts()
        _ = sut.check(makeMeasuredSession(tokens: 3600), budget: .default)
        let overflowed = makeMeasuredSession(tokens: 3700, overflow: Session.Overflow(tokenCount: 4308, contextSize: 4096, timestamp: 1))

        XCTAssertEqual(
            sut.check(overflowed, budget: .default),
            ThresholdAlerts.Alert(
                session: key, kind: .exceeded, contextMeasurement: overflowed.contextMeasurement, contextSize: 4096, needed: 4308))
        XCTAssertNil(sut.check(overflowed, budget: .default), "a repeat check")
    }

    func test_check_alertsOnlyExceededWhenTheSessionGoesStraightPastCritical() {
        var sut = ThresholdAlerts()
        _ = sut.check(makeMeasuredSession(tokens: 2000), budget: .default)

        let overflowed = makeMeasuredSession(tokens: 2000, overflow: Session.Overflow(timestamp: 1))
        XCTAssertEqual(sut.check(overflowed, budget: .default)?.kind, .exceeded)
        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 3700, overflow: Session.Overflow(timestamp: 1)), budget: .default))
    }

    func test_check_alertsExceededPastTheContextSizeWithoutAnOverflowAndNoNeededCount() {
        var sut = ThresholdAlerts()

        let alert = sut.check(makeMeasuredSession(tokens: 4097), budget: .default)

        XCTAssertEqual(alert?.kind, .exceeded)
        XCTAssertNil(alert?.needed)
    }

    func test_check_describesTheSessionByItsOwnContextSizeWhenTheOverflowReportsAnother() {
        var sut = ThresholdAlerts()
        let session = makeMeasuredSession(
            tokens: 9000, contextSize: 4096, overflow: Session.Overflow(tokenCount: 9000, contextSize: 8192, timestamp: 1))

        let alert = sut.check(session, budget: .default)

        XCTAssertEqual(alert?.contextSize, 4096)
        XCTAssertEqual(alert?.fill, 9000.0 / 4096)
    }

    func test_check_staysQuietWhenALevelFallsAndRisesAgain() {
        var sut = ThresholdAlerts()
        _ = sut.check(makeMeasuredSession(tokens: 3600), budget: .default)

        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 2000), budget: .default))
        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 3600), budget: .default))
    }

    func test_check_alertsEachSessionOnItsOwn() {
        var sut = ThresholdAlerts()

        XCTAssertEqual(sut.check(makeMeasuredSession(tokens: 3600), budget: .default)?.kind, .critical)
        XCTAssertEqual(sut.check(makeMeasuredSession(other, tokens: 3600), budget: .default)?.kind, .critical)
    }

    func test_acknowledge_silencesWhatTheSessionHasReachedButNotWhatItReachesLater() {
        var sut = ThresholdAlerts()
        sut.acknowledge(makeMeasuredSession(tokens: 3600), budget: .default)

        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 3600), budget: .default))
        XCTAssertEqual(sut.check(makeMeasuredSession(tokens: 3600, overflow: Session.Overflow(timestamp: 1)), budget: .default)?.kind, .exceeded)
    }

    func test_acknowledge_ofASessionBelowCriticalLeavesItsAlertsDue() {
        var sut = ThresholdAlerts()
        sut.acknowledge(makeMeasuredSession(tokens: 2700), budget: .default)

        XCTAssertEqual(sut.check(makeMeasuredSession(tokens: 3600), budget: .default)?.kind, .critical)
    }

    func test_check_countsTheKindsAFoldedKeyReachedAsTheSessions() {
        var sut = ThresholdAlerts()
        XCTAssertEqual(sut.check(makeMeasuredSession(logKey, tokens: 3600), budget: .default)?.kind, .critical)

        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 3600), foldedKeys: [logKey], budget: .default))
    }

    func test_check_movesAFoldedKeysKindsToTheSession() {
        var sut = ThresholdAlerts()
        _ = sut.check(makeMeasuredSession(logKey, tokens: 3600), budget: .default)
        _ = sut.check(makeMeasuredSession(tokens: 2000), foldedKeys: [logKey], budget: .default)

        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 3600), budget: .default), "the session holds them")
        XCTAssertEqual(sut.check(makeMeasuredSession(logKey, tokens: 3600), budget: .default)?.kind, .critical, "the merged key no longer does")
    }

    func test_retain_forgetsTheOtherSessionsAndKeepsTheGivenOnes() {
        var sut = ThresholdAlerts()
        _ = sut.check(makeMeasuredSession(tokens: 3600), budget: .default)
        _ = sut.check(makeMeasuredSession(other, tokens: 3600), budget: .default)

        sut.retain(only: [key])

        XCTAssertNil(sut.check(makeMeasuredSession(tokens: 3600), budget: .default), "kept")
        XCTAssertEqual(sut.check(makeMeasuredSession(other, tokens: 3600), budget: .default)?.kind, .critical, "forgotten")
    }

    // MARK: - Helpers

    private let key = Session.Key(pid: 100, session: "100-1")
    private let other = Session.Key(pid: 100, session: "100-2")
    private let logKey = Session.Key(pid: 100, session: "LOG-S1")
}
