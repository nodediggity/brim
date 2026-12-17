import BrimCore
import Foundation
import XCTest

final class AlertNotificationPresenterTests: XCTestCase {
    func test_critical_givesTheAppThePercentageTheTitleAndTheCounts() {
        let notification = map(alert(.critical, tokens: 3_600, size: 4_096))

        XCTAssertEqual(notification.title, "Notes is at 88% of its context")
        XCTAssertEqual(notification.body, "Session 1 · 10:40 · 3,600 / 4,096 tokens. It's past the critical level.")
    }

    func test_title_isTheUsersNameForTheSessionWhenItHasOne() {
        let notification = map(alert(.critical, tokens: 3_600, size: 4_096), name: "Trip planner chat")

        XCTAssertEqual(notification.body, "Trip planner chat · 3,600 / 4,096 tokens. It's past the critical level.")
    }

    func test_exceeded_givesWhatTheRequestNeededAndWhatTheWindowHolds() {
        let notification = map(alert(.exceeded, tokens: 3_700, size: 4_096, needed: 4_308), name: "Trip planner chat")

        XCTAssertEqual(notification.title, "Notes ran out of context")
        XCTAssertEqual(notification.body, "Trip planner chat · a request needed 4,308 tokens; the window holds 4,096.")
    }

    func test_exceeded_withoutWhatTheRequestNeededGivesTheWindowsSize() {
        let notification = map(alert(.exceeded, tokens: 3_700, size: 4_096))

        XCTAssertEqual(notification.body, "Session 1 · 10:40 · a request exceeded the 4,096-token window.")
    }

    func test_exceeded_withoutTheWindowsSizeNamesTheContextWindow() {
        let notification = map(alert(.exceeded, tokens: 3_700, size: nil, needed: 4_308))

        XCTAssertEqual(notification.body, "Session 1 · 10:40 · a request exceeded the context window.")
    }

    func test_exceeded_givesTheSizeTheOverflowReportedOverTheSessions() {
        let origin = Event.Origin(udid: "A1B2", pid: 100, process: "Notes")
        let session = makeAggregator(applying: [
            makeEvent(makeRequestCompleted("s1", "r1", contextSize: 4_096), origin: origin, timestamp: tenFortyMs),
            makeEvent(
                .contextExceeded(Event.ContextExceeded(session: "s1", tokenCount: 8_300, contextSize: 8_192)), origin: origin, timestamp: tenFortyMs),
        ]).session(key)!

        let notification = map(alert(.exceeded, tokens: 8_300, size: 4_096, needed: 8_300), session: session, name: "Checkout")

        XCTAssertEqual(notification.body, "Checkout · a request needed 8,300 tokens; the window holds 8,192.")
    }

    func test_critical_saysAboutForAnEstimateOnly() {
        XCTAssertEqual(
            map(alert(.critical, tokens: 3_600, exactness: .estimated, size: 4_096)).body,
            "Session 1 · 10:40 · about 3,600 / 4,096 tokens. It's past the critical level.")
        XCTAssertEqual(
            map(alert(.critical, tokens: 3_600, exactness: .counted, size: 4_096)).body,
            "Session 1 · 10:40 · 3,600 / 4,096 tokens. It's past the critical level.")
    }

    func test_numbers_areFormattedForTheLocale() {
        let notification = map(alert(.critical, tokens: 3_600, size: 4_096), locale: Locale(identifier: "de_DE"))

        XCTAssertEqual(notification.title, "Notes is at 88\u{00A0}% of its context")
        XCTAssertTrue(notification.body.contains("3.600 / 4.096"), notification.body)
    }

    func test_title_namesTheProcessByItsIDWithoutAnAppName() {
        let notification = map(alert(.exceeded, tokens: 3_700, size: 4_096), session: makeSession(process: nil))

        XCTAssertEqual(notification.title, "pid 100 ran out of context")
    }

    func test_identifier_isTheSessionsKeyAndTheKind() {
        XCTAssertEqual(map(alert(.critical, tokens: 3_600, size: 4_096)).identifier, "A1B2/100/s1-critical")
        XCTAssertEqual(map(alert(.exceeded, tokens: 3_700, size: 4_096)).identifier, "A1B2/100/s1-exceeded")
        XCTAssertEqual(map(alert(.exceeded, tokens: 3_700, size: 4_096)).session, key)
    }

    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "Notifications")
    }

    // MARK: - Helpers

    private let key = Session.Key(udid: "A1B2", pid: 100, session: "s1")
    /// 10:40 UTC.
    private let tenFortyMs: Double = 1_799_971_200_000 + 10 * 3_600_000 + 40 * 60_000
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func map(
        _ alert: ThresholdAlerts.Alert, session: Session? = nil, name: String? = nil, locale: Locale = Locale(identifier: "en_GB")
    ) -> AlertNotification {
        AlertNotificationPresenter.notification(
            for: alert, of: session ?? makeSession(process: "Notes"), number: 1, name: name, locale: locale, calendar: utc)
    }

    private func alert(
        _ kind: ThresholdAlerts.Kind, tokens: Int, exactness: Event.Exactness = .exact, size: Int?, needed: Int? = nil
    ) -> ThresholdAlerts.Alert {
        ThresholdAlerts.Alert(
            session: key, kind: kind,
            contextMeasurement: Session.ContextMeasurement(tokens: tokens, exactness: exactness, basis: .request("r1"), timestamp: tenFortyMs),
            contextSize: size, needed: needed)
    }

    private func makeSession(process: String?) -> Session {
        let origin = Event.Origin(udid: "A1B2", pid: 100, process: process)
        let aggregator = makeAggregator(applying: [makeEvent(makeSessionStarted("s1"), origin: origin, timestamp: tenFortyMs)])
        return aggregator.session(key)!
    }
}
