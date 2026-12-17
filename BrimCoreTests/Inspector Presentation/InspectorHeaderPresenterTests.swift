import BrimCore
import Foundation
import XCTest

final class InspectorHeaderPresenterTests: XCTestCase {
    func test_title_joinsTheAppAndTheSession() {
        let header = map(makeSession(bundleID: "com.example.RecipeRemix"), number: 2)

        XCTAssertEqual(header.title, "RecipeRemix — Session 2 · 10:40")
        XCTAssertEqual(header.avatar, AvatarViewModel(initials: "RR", colorIndex: 4))
    }

    func test_title_takesTheSessionsName() {
        XCTAssertEqual(map(makeSession(), name: "Checkout").title, "RecipeRemix — Checkout")
    }

    func test_subtitles_nameTheSimulatorAndCountTheRequests() {
        let session = makeSession(udid: "SIM-A", requests: [request(1), request(2)])
        let simulators = [makeDevice(udid: "SIM-A", name: "iPhone 17 Pro", state: "Booted")]

        let header = map(session, simulators: simulators)

        XCTAssertEqual(header.subtitle, "iPhone 17 Pro · iOS 27.1 · 2 requests")
        XCTAssertEqual(header.windowSubtitle, "iPhone 17 Pro · iOS 27.1 · macOS 27.0 model · 2 requests")
    }

    func test_subtitles_leaveOutASimulatorThatIsNotListed() {
        let header = map(makeSession(udid: "SIM-A", requests: [request(1)]))

        XCTAssertEqual(header.subtitle, "1 request")
        XCTAssertEqual(header.windowSubtitle, "macOS 27.0 model · 1 request")
    }

    func test_fill_drawsTheSessionsGlyphAndItsCountsInItsLevel() {
        let session = makeMeasuredSession(tokens: 2618, exactness: .exact)

        let header = map(session)

        XCTAssertEqual(
            header.fill.glyph,
            MenuBarPresenter.map(
                sessions: [session], budget: .default, isPaused: false, sourceProblem: false, locale: Locale(identifier: "en_GB")))
        XCTAssertEqual(header.fill.counts, "· 2,618 / 4,096")
        XCTAssertEqual(header.fill.tokens, 2618)
        XCTAssertEqual(header.fill.level, .warning)
    }

    func test_fill_givesItsExactnessInItsToolTipAndWhenSpoken() {
        let header = map(makeMeasuredSession(tokens: 2618, exactness: .counted))

        XCTAssertEqual(header.fill.toolTip, "Counted: measured with tokenCount(for:). May omit framework overhead.")
        XCTAssertEqual(header.fill.accessibilityLabel, "64% of context used, 2,618 of 4,096 tokens, counted")
    }

    func test_fill_ofAnUnmeasuredSessionIsUnknown() {
        let header = map(makeSession())

        XCTAssertEqual(header.fill.counts, "· — / —")
        XCTAssertEqual(header.fill.level, .unknown)
        XCTAssertEqual(header.fill.toolTip, "No token count for this item.")
        XCTAssertEqual(header.fill.accessibilityLabel, "Context use unknown, unknown of unknown tokens, no data")
    }

    func test_fill_ofAnOverflowedSessionIsFull() {
        let header = map(makeMeasuredSession(tokens: 4308, exactness: .exact, overflow: overflow(at: 0)))

        XCTAssertEqual(header.fill.level, .exceeded)
        XCTAssertEqual(header.fill.accessibilityLabel, "Context full, 4,308 of 4,096 tokens, exact")
    }

    func test_fill_groupsDigitsForTheLocale() {
        XCTAssertEqual(map(makeMeasuredSession(tokens: 2618, exactness: .exact), locale: Locale(identifier: "de_DE")).fill.counts, "· 2.618 / 4.096")
    }

    func test_controls_areWordedForTheBar() {
        let header = map(makeSession())

        XCTAssertEqual(header.backTitle, "Back")
        XCTAssertEqual(header.backToolTip, "Back to the session")
        XCTAssertEqual(header.fillTitle, "Context")
        XCTAssertEqual(header.viewTitle, "View")
        XCTAssertEqual(header.tokensTitle, "Tokens")
        XCTAssertEqual(header.timingTitle, "Timing")
        XCTAssertEqual(header.compareTitle, "Compare…")
        XCTAssertEqual(header.compareToolTip, "Compare this run with another, e.g. before and after a prompt change.")
        XCTAssertEqual(header.exportTitle, "Export Session")
        XCTAssertEqual(header.exportToolTip, "Save this session's events and a readable summary.")
        XCTAssertEqual(header.openInWindowTitle, "Open in Window")
        XCTAssertEqual(header.openInWindowToolTip, "Open the inspector in its own window, which stays open while you use the Simulator")
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    /// 10:40 UTC.
    private let tenFortyMs: Double = 1_799_971_200_000 + 10 * 3_600_000 + 40 * 60_000

    private func map(
        _ session: Session, number: Int? = 1, name: String? = nil, simulators: [SimulatorDevice] = [], locale: Locale = Locale(identifier: "en_GB")
    ) -> InspectorHeaderViewModel {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return InspectorHeaderPresenter.map(
            session: session, number: number, name: name, simulators: simulators,
            host: HostModel(majorVersion: 27, minorVersion: 0, availability: .available), budget: .default, locale: locale, calendar: calendar)
    }

    private func makeSession(
        udid: String? = nil, bundleID: String? = nil, contextSize: Int? = nil, requests: [Session.Request] = [],
        contextMeasurement: Session.ContextMeasurement? = nil, overflow: Session.Overflow? = nil
    ) -> Session {
        Session(
            key: Session.Key(udid: udid, pid: 100, session: "s1"), bundleID: bundleID, process: "RecipeRemix", contextSize: contextSize,
            instructionsTokens: nil, toolDefinitionsTokens: nil, outputFormatTokens: nil, isImplicit: false, startedAt: tenFortyMs,
            lastActivity: nowMs, endedAt: nil, requests: requests, contextMeasurement: contextMeasurement, overflow: overflow)
    }

    private func makeMeasuredSession(tokens: Int, exactness: Event.Exactness, overflow: Session.Overflow? = nil) -> Session {
        makeSession(
            contextSize: 4096, requests: [request(1)],
            contextMeasurement: Session.ContextMeasurement(tokens: tokens, exactness: exactness, basis: .request("r1"), timestamp: nowMs - 1000),
            overflow: overflow)
    }

    private func request(_ number: Int) -> Session.Request {
        Session.Request(id: RequestID(rawValue: "r\(number)"), startedAt: nowMs - Double(10_000 - number), completedAt: nowMs - 1000)
    }
}
