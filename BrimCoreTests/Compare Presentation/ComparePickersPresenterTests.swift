import BrimCore
import Foundation
import XCTest

final class ComparePickersPresenterTests: XCTestCase {
    func test_picker_namesTheAppAndTheSession() {
        let run = makeRun("s1", requests: 2)

        let pickers = map(runs: [run], a: run, numbers: [run.key: 2])

        XCTAssertEqual(pickers.a.badge, "A")
        XCTAssertEqual(pickers.a.title, "RecipeRemix · Session 2 · 10:40")
        XCTAssertTrue(pickers.a.isChosen)
        XCTAssertEqual(pickers.a.chosen, run.key)
    }

    func test_picker_takesTheSessionsName() {
        let run = makeRun("s1")

        XCTAssertEqual(map(runs: [run], b: run, names: [run.key: "Trip planner chat"]).b.title, "RecipeRemix · Trip planner chat")
    }

    func test_pickerDetail_namesTheSimulatorAndCountsTheRequestsAndTokens() {
        let run = makeRun("s1", udid: "SIM-A", requests: 5, tokens: 2618)
        let simulators = [makeDevice(udid: "SIM-A", name: "iPhone 17 Pro", state: "Booted")]

        XCTAssertEqual(map(runs: [run], a: run, simulators: simulators).a.detail, "iPhone 17 Pro · 5 requests · 2,618 tokens")
    }

    func test_pickerDetail_leavesOutASimulatorThatIsNotListedAndCountsOneRequest() {
        let run = makeRun("s1", udid: "SIM-A", requests: 1, tokens: 900)

        XCTAssertEqual(map(runs: [run], a: run).a.detail, "1 request · 900 tokens")
    }

    func test_pickerDetail_withUnknownTokens() {
        let run = makeRun("s1", requests: 1, tokens: nil)

        let picker = map(runs: [run], a: run).a

        XCTAssertEqual(picker.detail, "1 request · — tokens")
        XCTAssertEqual(picker.detailToolTip, "No token count for this item.")
    }

    func test_pickerDetail_givesTheTokensExactnessInItsToolTipAndWhenSpoken() {
        let run = makeRun("s1", requests: 5, tokens: 2618, exactness: .counted)

        let picker = map(runs: [run], b: run, names: [run.key: "Checkout"]).b

        XCTAssertEqual(picker.detailToolTip, "Counted: measured with tokenCount(for:). May omit framework overhead.")
        XCTAssertEqual(picker.accessibilityLabel, "Run B")
        XCTAssertEqual(picker.accessibilityValue, "RecipeRemix · Checkout, 5 requests · 2,618 tokens, counted")
    }

    func test_picker_withoutARunAsksForOne() {
        let pickers = map(runs: [])

        XCTAssertEqual(pickers.a.title, "Choose a run")
        XCTAssertNil(pickers.a.detail)
        XCTAssertNil(pickers.a.detailToolTip)
        XCTAssertFalse(pickers.a.isChosen)
        XCTAssertNil(pickers.a.chosen)
        XCTAssertEqual(pickers.a.accessibilityLabel, "Run A")
        XCTAssertEqual(pickers.a.accessibilityValue, "Choose a run")
        XCTAssertEqual(pickers.b.badge, "B")
    }

    func test_entries_listTheRunsInOrderWithTheirDetail() {
        let first = makeRun("s1", requests: 5, tokens: 2277)
        let second = makeRun("s2", requests: 1, tokens: 900)

        let pickers = map(runs: [first, second], numbers: [first.key: 2, second.key: 1], names: [second.key: "Checkout"])

        XCTAssertEqual(
            pickers.entries,
            [
                ComparePickersViewModel.Entry(key: first.key, title: "RecipeRemix · Session 2 · 10:40", detail: "5 requests · 2,277 tokens"),
                ComparePickersViewModel.Entry(key: second.key, title: "RecipeRemix · Checkout", detail: "1 request · 900 tokens"),
            ])
    }

    func test_swap_isWorded() {
        let pickers = map(runs: [])

        XCTAssertEqual(pickers.swapToolTip, "Swap A and B")
        XCTAssertEqual(pickers.swapAccessibilityLabel, "Swap runs A and B")
    }

    func test_note_isNoneForTwoDifferentRuns() {
        let (a, b) = (makeRun("s1"), makeRun("s2"))

        XCTAssertNil(map(runs: [a, b], a: a, b: b).note)
    }

    func test_note_asksForTwoDifferentRunsWhenBothAreTheSame() {
        let run = makeRun("s1")

        XCTAssertEqual(map(runs: [run], a: run, b: run).note, "Pick two different runs.")
    }

    func test_note_saysCompareNeedsTwoRunsWithFewer() {
        let run = makeRun("s1")

        XCTAssertEqual(map(runs: [run], b: run).note, "Compare needs two runs with token counts. Run your app twice, before and after a change.")
    }

    func test_note_asksForARunForEachWhenOneIsMissing() {
        let (a, b) = (makeRun("s1"), makeRun("s2"))

        XCTAssertEqual(map(runs: [a, b], b: b).note, "Pick a run for A and for B.")
    }

    func test_numbers_areGroupedForTheLocale() {
        let run = makeRun("s1", requests: 1, tokens: 2618)

        XCTAssertEqual(map(runs: [run], a: run, locale: Locale(identifier: "de_DE")).a.detail, "1 request · 2.618 tokens")
    }

    func test_localizedStrings_haveKeysForAllSupportedLocalizations() throws {
        assertLocalizedKeysExist(in: try brimCoreBundle(), "Compare")
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    /// 10:40 UTC.
    private let tenFortyMs: Double = 1_799_971_200_000 + 10 * 3_600_000 + 40 * 60_000

    private func map(
        runs: [Session], a: Session? = nil, b: Session? = nil, numbers: [Session.Key: Int] = [:], names: [Session.Key: String] = [:],
        simulators: [SimulatorDevice] = [], locale: Locale = Locale(identifier: "en_GB")
    ) -> ComparePickersViewModel {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return ComparePickersPresenter.map(
            runs: runs, a: a, b: b, numbers: numbers, names: names, simulators: simulators, locale: locale, calendar: calendar)
    }

    private func makeRun(
        _ id: SessionID, udid: String? = nil, requests: Int = 1, tokens: Int? = 1_000, exactness: Event.Exactness = .exact
    ) -> Session {
        Session(
            key: Session.Key(udid: udid, pid: 100, session: id), process: "RecipeRemix", contextSize: 4096,
            instructionsTokens: nil, toolDefinitionsTokens: nil, outputFormatTokens: nil, isImplicit: false, startedAt: tenFortyMs,
            lastActivity: nowMs, endedAt: nil, requests: makeCompletedRequests(Array(repeating: total(1_000), count: requests)),
            contextMeasurement: tokens.map { Session.ContextMeasurement(tokens: $0, exactness: exactness, basis: .request("r1"), timestamp: nowMs) })
    }
}
