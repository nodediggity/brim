import BrimCore
import Foundation
import XCTest

final class FocusPresenterTests: XCTestCase {
    func test_map_showsTheSessionCardFirst() {
        let session = makeSession(requests: [completed(1, total: 450)])

        XCTAssertEqual(map(session).session, SessionCardPresenter.map(session: session, inputs: inputs(for: session, locale: british)))
    }

    // MARK: Turns left

    func test_turnsLeft_estimatesTheTurnsThatFitAtTheAveragePace() {
        let session = makeSession(contextTokens: 1950, requests: [completed(1, total: 450), completed(2, total: 1200), completed(3, total: 1950)])

        XCTAssertEqual(
            map(session).outlook,
            .turnsLeft(
                TurnsLeftCardViewModel(
                    text: StyledText(text: "About 2 more turns at the current pace", bold: ["2 more turns"], italic: ["About"]), turns: 2,
                    badge: ExactnessBadgeViewModel(
                        exactness: .estimated, text: "~ EST.", toolTip: "Heuristic estimate.", accessibilityLabel: "Exactness: estimated"),
                    toolTip: "Tokens left divided by the average growth per request after the first.",
                    accessibilityLabel: "Estimate: about 2 more turns at the current pace")))
    }

    func test_turnsLeft_saysTurnForOneAndTurnsForNone() {
        let one = makeSession(contextTokens: 2000, requests: [completed(1, total: 450), completed(2, total: 2000)])
        let none = makeSession(contextTokens: 4000, requests: [completed(1, total: 450), completed(2, total: 4000)])

        guard case .turnsLeft(let oneCard) = map(one).outlook, case .turnsLeft(let noneCard) = map(none).outlook else {
            return XCTFail("Expected turns-left cards")
        }
        XCTAssertEqual(oneCard.text.text, "About 1 more turn at the current pace")
        XCTAssertEqual(oneCard.text.bold, ["1 more turn"])
        XCTAssertEqual(oneCard.accessibilityLabel, "Estimate: about 1 more turn at the current pace")
        XCTAssertEqual(noneCard.text.text, "About 0 more turns at the current pace")
    }

    func test_outlook_isNoneWithoutAnEstimate() {
        XCTAssertNil(map(makeSession(requests: [completed(1, total: 450)])).outlook)
    }

    // MARK: Overflow

    func test_overflow_namesTheRequestThatRanOutAndByHowMuch() {
        let session = makeSession(
            requests: [completed(1, total: 450), completed(2, total: 2900)], overflow: Session.Overflow(tokenCount: 4500, timestamp: nowMs))

        XCTAssertEqual(
            map(session).outlook,
            .overflow(
                OverflowCardViewModel(
                    title: "Request 2 ran out of context",
                    needed: OverflowCardViewModel.Needed(
                        text: StyledText(text: "It needed 4,500 tokens; the window holds 4,096.", bold: ["4,500", "4,096"]),
                        toolTip: "Exact: reported by the Foundation Models framework.",
                        accessibilityLabel: "It needed 4,500 tokens, exact; the window holds 4,096.",
                        over: "404 over."),
                    unknownNeeded: nil,
                    advice: OverflowCardViewModel.Advice(
                        text: "Earlier turns are 71% of the window. Try:",
                        tips: ["• Start a new session and carry a summary forward", "• Trim or shorten earlier turns"]),
                    openInspectorTitle: "Open in Inspector")))
    }

    func test_overflow_takesTheWindowTheOverflowReportedAndSaysNothingOverWithinIt() throws {
        let session = makeSession(
            requests: [completed(1, total: 450)], overflow: Session.Overflow(tokenCount: 4500, contextSize: 8192, timestamp: nowMs))

        let needed = try XCTUnwrap(overflowCard(map(session))?.needed)

        XCTAssertEqual(needed.text.text, "It needed 4,500 tokens; the window holds 8,192.")
        XCTAssertNil(needed.over)
        XCTAssertEqual(try XCTUnwrap(overflowCard(map(session))?.advice?.text), "Earlier turns are 5% of the window. Try:")
    }

    func test_overflow_withoutANeededCountSaysSo() throws {
        let card = try XCTUnwrap(overflowCard(map(makeSession(overflow: Session.Overflow(timestamp: nowMs)))))

        XCTAssertEqual(card.title, "Ran out of context")
        XCTAssertNil(card.needed)
        XCTAssertEqual(card.unknownNeeded, "The framework didn't report how many tokens it needed.")
        XCTAssertNil(card.advice, "Expected no advice without a request total")
    }

    func test_overflow_adviceLeavesOutTheInstructions() throws {
        let session = makeSession(requests: [completed(1, total: 2900)], instructionsTokens: 400, overflow: Session.Overflow(timestamp: nowMs))

        XCTAssertEqual(try XCTUnwrap(overflowCard(map(session))?.advice?.text), "Earlier turns are 61% of the window. Try:")
    }

    func test_overflow_isShownInsteadOfTheTurnsLeft() {
        let session = makeSession(
            contextTokens: 1950, requests: [completed(1, total: 450), completed(2, total: 1200), completed(3, total: 1950)],
            overflow: Session.Overflow(timestamp: nowMs))

        XCTAssertNotNil(overflowCard(map(session)))
    }

    // MARK: Recent requests

    func test_requests_listTheEightNewestNewestFirst() throws {
        let requests = (1...9).map { completed($0, total: 400 + 50 * $0) }

        let card = try XCTUnwrap(map(makeSession(requests: requests)).requests)

        XCTAssertEqual(card.title, "Recent requests")
        XCTAssertEqual(card.order, "newest first")
        XCTAssertEqual(card.columns, ["#", "Input", "Cached", "Output", "Time", "Growth"])
        XCTAssertEqual(card.rows.map(\.number), ["9", "8", "7", "6", "5", "4", "3", "2"])
    }

    func test_requests_rowShowsItsCountsTimeAndGrowth() throws {
        let card = try XCTUnwrap(map(makeSession(requests: [completed(1, total: 450), completed(2, total: 1982, durationMs: 850)])).requests)

        XCTAssertEqual(
            card.rows[0],
            RecentRequestsViewModel.Row(
                number: "2", input: "1,682", cached: "12", output: "300", time: .duration("850 ms"), growth: .plain("+1,532"),
                toolTip: "Exact: reported by the Foundation Models framework.",
                accessibilityLabel: "Request 2, input 1,682, cached 12, output 300, 850 ms, grew 1,532 tokens, exact"))
        XCTAssertEqual(card.rows[1].growth, .setup("+450", caption: "setup"))
        XCTAssertEqual(card.rows[1].accessibilityLabel, "Request 1, input 150, cached 12, output 300, 2.1 s, setup 450 tokens, exact")
    }

    func test_requests_highlightTheLargestGrowthAndNoteIt() throws {
        let requests = [completed(1, total: 450), completed(2, total: 1000), completed(3, total: 1300), completed(4, total: 1200)]

        let card = try XCTUnwrap(map(makeSession(requests: requests)).requests)

        XCTAssertEqual(card.rows.map(\.growth), [.plain("-100"), .plain("+300"), .largest("▲ +550"), .setup("+450", caption: "setup")])
        XCTAssertEqual(card.rows[2].accessibilityLabel, "Request 2, input 700, cached 12, output 300, 2.1 s, grew 550 tokens, largest growth, exact")
        XCTAssertEqual(card.footer?.note, "Request 2 grew the context most: its prompt added 250 tokens.")
    }

    func test_requests_noteTheLargestGrowthWithoutWhatItsPromptAdded() throws {
        var requests = [completed(1, total: 450), completed(2, total: 1000), completed(3, total: 1300)]
        requests[1].usage?.input = nil

        let card = try XCTUnwrap(map(makeSession(requests: requests)).requests)

        XCTAssertEqual(card.footer?.note, "Request 2 grew the context most.")
    }

    func test_requests_footerBadgesTheNewestCountedRequest() throws {
        let requests = [completed(1, total: 450, exactness: .estimated), completed(2, total: 900, exactness: .counted), started(3)]

        let card = try XCTUnwrap(map(makeSession(requests: requests)).requests)

        XCTAssertEqual(card.footer?.badge.exactness, .counted)
        XCTAssertNil(card.footer?.note, "Expected no note with a single turn")
    }

    func test_requests_rowsWithoutCounts() throws {
        let requests = [Session.Request(id: "r1", startedAt: nowMs - 5000, completedAt: nowMs - 4000), started(2)]

        let card = try XCTUnwrap(map(makeSession(requests: requests)).requests)

        XCTAssertEqual(
            card.rows[0],
            RecentRequestsViewModel.Row(
                number: "2", input: "—", cached: "—", output: "—", time: .responding, growth: .unknown("—"), toolTip: nil,
                accessibilityLabel: "Request 2: responding"))
        XCTAssertEqual(card.rows[1].time, .duration("—"))
        XCTAssertEqual(card.rows[1].accessibilityLabel, "Request 1: no token counts")
        XCTAssertNil(card.footer)
    }

    func test_requests_aFailedRequestSaysSoInPlaceOfItsGrowth() throws {
        var failed = Session.Request(id: "r1", startedAt: nowMs - 5000, completedAt: nowMs - 4000)
        failed.failed = true

        let card = try XCTUnwrap(map(makeSession(requests: [failed])).requests)

        XCTAssertEqual(card.rows[0].growth, .failed("failed"))
        XCTAssertEqual(card.rows[0].accessibilityLabel, "Request 1: failed")
    }

    func test_requests_requestStillOpenInAnIdleSessionShowsNoSpinner() throws {
        let session = makeSession(lastActivity: nowMs - 600_000, requests: [started(1)])

        XCTAssertEqual(try XCTUnwrap(map(session).requests).rows[0].time, .duration("—"))
    }

    func test_requests_durationsInMillisecondsOrTenthsOfASecondForTheLocale() throws {
        let requests = [
            completed(1, total: 450, durationMs: 999.4), completed(2, total: 900, durationMs: 1000), completed(3, total: 950, durationMs: 2660),
        ]

        let card = try XCTUnwrap(map(makeSession(requests: requests), locale: Locale(identifier: "de_DE")).requests)

        XCTAssertEqual(card.rows.map(\.time), [.duration("2,7 s"), .duration("1,0 s"), .duration("999 ms")])
    }

    func test_requests_durationThatRoundsToASecondReadsInSeconds() throws {
        let card = try XCTUnwrap(map(makeSession(requests: [completed(1, total: 450, durationMs: 999.6)])).requests)

        XCTAssertEqual(card.rows.map(\.time), [.duration("1.0 s")])
    }

    func test_requests_areLeftOutWithoutARequest() {
        XCTAssertNil(map(makeSession()).requests)
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private let british = Locale(identifier: "en_GB")
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func map(_ session: Session, locale: Locale? = nil) -> FocusViewModel {
        FocusPresenter.map(session: session, inputs: inputs(for: session, locale: locale ?? british))
    }

    private func inputs(for session: Session, locale: Locale) -> PopoverInputs {
        PopoverInputs(
            numbers: [session.key: 1], names: [session.key: "Checkout"], simulators: [],
            host: HostModel(majorVersion: 27, minorVersion: 0, availability: .available), budget: .default, now: nowMs, locale: locale,
            calendar: utc)
    }

    private func overflowCard(_ focus: FocusViewModel) -> OverflowCardViewModel? {
        guard case .overflow(let card) = focus.outlook else { return nil }
        return card
    }

    private func makeSession(
        contextTokens: Int? = nil, lastActivity: Double? = nil, requests: [Session.Request] = [], instructionsTokens: Int? = nil,
        overflow: Session.Overflow? = nil
    ) -> Session {
        Session(
            key: Session.Key(pid: 100, session: "s1"), process: "RecipeRemix", contextSize: 4096, instructionsTokens: instructionsTokens,
            isImplicit: false,
            startedAt: nowMs - 60_000,
            lastActivity: lastActivity ?? nowMs, requests: requests,
            contextMeasurement: contextTokens.map {
                Session.ContextMeasurement(tokens: $0, exactness: .exact, basis: .request("r1"), timestamp: nowMs)
            }, overflow: overflow)
    }

    /// Output 300 and cached 12, so the input is the total less 300.
    private func completed(_ number: Int, total: Int, durationMs: Double = 2100, exactness: Event.Exactness = .exact) -> Session.Request {
        Session.Request(
            id: RequestID(rawValue: "r\(number)"), startedAt: nowMs - Double(10_000 - number * 100),
            completedAt: nowMs - Double(10_000 - number * 100 - 50),
            usage: Event.TokenUsage(input: total - 300, cached: 12, output: 300, total: total, exactness: exactness),
            timing: Event.RequestTiming(durationMs: durationMs, ttftMs: nil))
    }

    private func started(_ number: Int) -> Session.Request {
        Session.Request(id: RequestID(rawValue: "r\(number)"), startedAt: nowMs - 1000)
    }
}
