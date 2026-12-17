import BrimCore
import Foundation
import XCTest

final class SessionCardPresenterTests: XCTestCase {
    func test_header_ofAnUnnamedAppNamesItsProcess() {
        let header = map(makeSession(process: nil), number: 2, simulators: []).header

        XCTAssertEqual(header.appName, "pid 100")
        XCTAssertEqual(header.avatar, AvatarViewModel(initials: "P1", colorIndex: 3))
    }

    func test_header_namesTheAppTheSessionAndItsDevice() {
        let session = makeSession(udid: "SIM-A", bundleID: "com.example.RecipeRemix", process: "RecipeRemix")
        let simulators = [makeDevice(udid: "SIM-A", name: "iPhone 17 Pro", state: "Booted")]

        let header = map(session, number: 2, simulators: simulators).header

        XCTAssertEqual(header.key, session.key)
        XCTAssertEqual(header.appName, "RecipeRemix")
        XCTAssertEqual(header.avatar, AvatarViewModel(initials: "RR", colorIndex: 4))
        XCTAssertEqual(header.title, "Session 2 · 10:40")
        XCTAssertEqual(header.titleToolTip, "Double-click to rename")
        XCTAssertEqual(header.name, "")
        XCTAssertEqual(header.namePlaceholder, "Session name")
        XCTAssertEqual(header.deviceLine, "iPhone 17 Pro · iOS 27.1")
        XCTAssertEqual(header.actionsAccessibilityLabel, "Session actions")
        XCTAssertEqual(
            header.actions,
            [
                SessionMenuItem(action: .rename, title: "Rename Session…"),
                SessionMenuItem(
                    action: .relaunch(AppRelaunchTarget(process: session.key.processID, bundleID: "com.example.RecipeRemix")),
                    title: "Relaunch RecipeRemix with Probe", isEnabled: false),
            ])
    }

    func test_header_ofANamedSessionShowsTheNameAndOffersToClearIt() {
        let header = map(makeSession(), number: 2, name: "Checkout").header

        XCTAssertEqual(header.title, "Checkout")
        XCTAssertEqual(header.name, "Checkout")
        XCTAssertEqual(header.actions.map(\.action).prefix(2), [.rename, .clearName])
        XCTAssertEqual(header.actions.map(\.title).prefix(2), ["Rename Session…", "Clear Name"])
    }

    func test_header_offersToRelaunchTheAppWithTheProbeWhenItCanBe() {
        let session = makeSession(udid: simulatorUDID, bundleID: "com.example.RecipeRemix")
        let simulators = [makeDevice(udid: simulatorUDID, state: "Booted")]
        let ready = AppRelaunches(probeServerIsOn: true, probeIsBundled: true)
        let running = AppRelaunches(probeServerIsOn: true, probeIsBundled: true, states: [session.key.processID: .running])

        let relaunch = map(session, simulators: simulators, relaunches: ready).header.actions.last

        XCTAssertEqual(
            relaunch,
            SessionMenuItem(
                action: .relaunch(AppRelaunchTarget(process: session.key.processID, bundleID: "com.example.RecipeRemix")),
                title: "Relaunch RecipeRemix with Probe"))
        XCTAssertEqual(map(session, simulators: [], relaunches: ready).header.actions.last?.isEnabled, false)
        XCTAssertEqual(map(session, simulators: simulators, relaunches: running).header.actions.last?.isEnabled, false)
    }

    func test_header_isRenamingOnlyWhileItsSessionIsBeingRenamed() {
        let session = makeSession()

        XCTAssertFalse(map(session).header.isRenaming)
        XCTAssertTrue(map(session, renaming: session.key).header.isRenaming)
        XCTAssertFalse(map(session, renaming: Session.Key(pid: 1, session: "other")).header.isRenaming)
    }

    func test_status_isRespondingWhileALiveSessionWaitsForAResponse() {
        let session = makeSession(lastActivity: nowMs - 599_999, requests: [Session.Request(id: "r1", startedAt: nowMs - 599_999)])

        XCTAssertEqual(map(session).header.status, .responding("Responding"))
    }

    func test_status_ofAnIdleSessionStillWaitingIsTheTimeSinceItsActivity() {
        let session = makeSession(lastActivity: nowMs - 600_000, requests: [Session.Request(id: "r1", startedAt: nowMs - 600_000)])

        XCTAssertEqual(map(session).header.status, .text("10m ago"))
    }

    func test_status_ofAnEndedSessionIsEnded() {
        let session = makeSession(lastActivity: nowMs, endedAt: nowMs, requests: [Session.Request(id: "r1", startedAt: nowMs)])

        XCTAssertEqual(map(session).header.status, .text("Ended"))
    }

    func test_status_otherwiseIsTheTimeSinceTheSessionsActivity() {
        XCTAssertEqual(map(makeSession(lastActivity: nowMs - 12_000)).header.status, .text("12s ago"))
    }

    func test_fill_showsTheWholePercentTheCountsAndTheRoomLeft() {
        let fill = map(makeMeasuredSession()).fill

        XCTAssertEqual(fill.amount, .percent("64%"))
        XCTAssertEqual(fill.percent, 64)
        XCTAssertEqual(fill.tokens, 2618)
        XCTAssertEqual(fill.level, .warning)
        XCTAssertEqual(fill.counts, "2,618 / 4,096 tokens")
        XCTAssertEqual(fill.countsEmphasis, "2,618")
        XCTAssertEqual(
            fill.badge,
            ExactnessBadgeViewModel(
                exactness: .exact, text: "EXACT", toolTip: "Reported by the Foundation Models framework.", accessibilityLabel: "Exactness: exact"))
        XCTAssertEqual(
            fill.tokensLeft,
            NumberViewModel(
                text: "1,478 tokens left", value: 1478, toolTip: "Exact: reported by the Foundation Models framework.",
                accessibilityLabel: "1,478 tokens left, exact"))
        XCTAssertEqual(fill.accessibilityLabel, "64% of context used, 2,618 of 4,096 tokens, exact, 1,478 tokens left")
    }

    func test_fill_fullOrUnknownHasNoPercentToRoll() {
        XCTAssertNil(map(makeMeasuredSession(tokens: 4200)).fill.percent)
        XCTAssertNil(map(makeSession()).fill.percent)
        XCTAssertNil(map(makeSession()).fill.tokens)
    }

    func test_fill_writesThePercentAsTheLocaleDoes() {
        XCTAssertEqual(map(makeMeasuredSession(), locale: Locale(identifier: "tr_TR")).fill.amount, .percent("%64"))
    }

    func test_fill_groupsTheCountsForTheLocale() {
        let fill = map(makeMeasuredSession(), locale: Locale(identifier: "de_DE")).fill

        XCTAssertEqual(fill.counts, "2.618 / 4.096 tokens")
        XCTAssertEqual(fill.countsEmphasis, "2.618")
    }

    func test_fill_badgesEachExactness() {
        let counted = map(makeMeasuredSession(exactness: .counted)).fill
        let estimated = map(makeMeasuredSession(exactness: .estimated)).fill

        XCTAssertEqual(
            counted.badge,
            ExactnessBadgeViewModel(
                exactness: .counted, text: "COUNTED", toolTip: "Measured with tokenCount(for:). May omit framework overhead.",
                accessibilityLabel: "Exactness: counted"))
        XCTAssertEqual(counted.tokensLeft?.toolTip, "Counted: measured with tokenCount(for:). May omit framework overhead.")
        XCTAssertEqual(
            estimated.badge,
            ExactnessBadgeViewModel(
                exactness: .estimated, text: "~ EST.", toolTip: "Heuristic estimate.", accessibilityLabel: "Exactness: estimated"))
        XCTAssertEqual(estimated.tokensLeft?.toolTip, "Estimated: a heuristic estimate.")
        XCTAssertEqual(estimated.tokensLeft?.accessibilityLabel, "1,478 tokens left, estimated")
    }

    func test_fill_withoutAMeasurementIsUnknownWithNoData() {
        let fill = map(makeSession(contextSize: 4096)).fill

        XCTAssertEqual(fill.amount, .unknown("—"))
        XCTAssertEqual(fill.level, .unknown)
        XCTAssertEqual(fill.counts, "— / 4,096 tokens")
        XCTAssertEqual(fill.countsEmphasis, "—")
        XCTAssertEqual(
            fill.badge,
            ExactnessBadgeViewModel(
                exactness: nil, text: "NO DATA", toolTip: "No token count for this item.", accessibilityLabel: "Exactness: no data"))
        XCTAssertNil(fill.tokensLeft)
        XCTAssertEqual(fill.accessibilityLabel, "Context use unknown, unknown of 4,096 tokens, no data")
    }

    func test_fill_ofAnOverflowedSessionIsFull() {
        let fill = map(makeMeasuredSession(overflow: Session.Overflow(tokenCount: 4500, timestamp: nowMs))).fill

        XCTAssertEqual(fill.amount, .full("Full"))
        XCTAssertEqual(fill.level, .exceeded)
        XCTAssertEqual(fill.tokensLeft?.text, "0 tokens left")
        XCTAssertEqual(fill.accessibilityLabel, "Context full, 2,618 of 4,096 tokens, exact, 0 tokens left")
    }

    func test_fill_followsTheBudgetsThresholds() {
        let budget = ContextBudget(warning: 0.5, critical: 0.6)!

        let fill = map(makeMeasuredSession(), budget: budget).fill

        XCTAssertEqual(fill.level, .critical)
    }

    func test_bar_showsThePartsAsSharesOfTheContextWithTheThresholdsMarked() {
        let bar = map(makeMeasuredSession()).bar

        XCTAssertEqual(
            bar.fill,
            .parts([
                .init(part: .instructions, fraction: 400.0 / 4096),
                .init(part: .earlierTurns, fraction: 1918.0 / 4096),
                .init(part: .latestResponse, fraction: 300.0 / 4096),
            ]))
        XCTAssertEqual(bar.level, .warning)
        XCTAssertEqual(
            bar.markers,
            [
                .init(level: .warning, position: 0.6, label: "60"),
                .init(level: .critical, position: 0.85, label: "85"),
            ])
        XCTAssertEqual(bar.accessibilityLabel, "Context 64%, warning")
    }

    func test_bar_withoutPartsIsOneFillOrNoneWhenUnknown() {
        XCTAssertEqual(map(makeSession(contextSize: 4096)).bar.fill, .single(0))
        XCTAssertEqual(map(makeSession(contextSize: 4096)).bar.accessibilityLabel, "Context —, unknown")
    }

    func test_bar_isStripedOnceTheContextIsExceeded() {
        let overflowed = map(makeMeasuredSession(overflow: Session.Overflow(timestamp: nowMs))).bar
        let over = map(makeMeasuredSession(tokens: 4200)).bar

        XCTAssertEqual(overflowed.fill, .stripes)
        XCTAssertEqual(overflowed.accessibilityLabel, "Context 64%, context exceeded")
        XCTAssertEqual(over.fill, .stripes)
        XCTAssertEqual(over.accessibilityLabel, "Context 103%, context exceeded")
    }

    func test_bar_namesEachLevel() {
        XCTAssertEqual(map(makeMeasuredSession(tokens: 1000)).bar.accessibilityLabel, "Context 24%, OK")
        XCTAssertEqual(map(makeMeasuredSession(tokens: 3600)).bar.accessibilityLabel, "Context 88%, critical")
    }

    func test_legend_listsThePartsWithTheirCountsAndHowTheSetupWasCounted() throws {
        let legend = try XCTUnwrap(map(makeMeasuredSession()).legend)

        XCTAssertEqual(
            legend.entries,
            [
                .init(
                    part: .instructions, label: "Instructions",
                    tokens: NumberViewModel(
                        text: "400", value: 400, toolTip: "Counted: measured with tokenCount(for:). May omit framework overhead.",
                        accessibilityLabel: "Instructions, 400 tokens, counted")),
                .init(
                    part: .earlierTurns, label: "Earlier turns",
                    tokens: NumberViewModel(
                        text: "1,918", value: 1918, toolTip: "Exact: reported by the Foundation Models framework.",
                        accessibilityLabel: "Earlier turns, 1,918 tokens, exact")),
                .init(
                    part: .latestResponse, label: "Latest response",
                    tokens: NumberViewModel(
                        text: "300", value: 300, toolTip: "Exact: reported by the Foundation Models framework.",
                        accessibilityLabel: "Latest response, 300 tokens, exact")),
                .init(
                    part: .free, label: "Free",
                    tokens: NumberViewModel(
                        text: "1,478", value: 1478, toolTip: "Exact: reported by the Foundation Models framework.",
                        accessibilityLabel: "Free, 1,478 tokens, exact")),
            ])
        XCTAssertEqual(legend.note, "Parts counted by Brim with Apple's token counter")
    }

    func test_legend_labelsEverySetupPart() throws {
        let session = makeMeasuredSession(toolDefinitionsTokens: 200, outputFormatTokens: 100)

        let legend = try XCTUnwrap(map(session).legend)

        XCTAssertEqual(
            legend.entries.map(\.label), ["Instructions", "Tool descriptions", "Output format", "Earlier turns", "Latest response", "Free"])
    }

    func test_legend_withoutSetupPartsHasNoNote() throws {
        let session = makeMeasuredSession(instructionsTokens: nil)

        let legend = try XCTUnwrap(map(session).legend)

        XCTAssertEqual(legend.entries.map(\.part), [.earlierTurns, .latestResponse, .free])
        XCTAssertNil(legend.note)
    }

    func test_legend_isLeftOutWithoutPartsOrOnceOverflowed() {
        XCTAssertNil(map(makeSession(contextSize: 4096)).legend)
        XCTAssertNil(map(makeMeasuredSession(overflow: Session.Overflow(timestamp: nowMs))).legend)
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    /// 10:40 UTC.
    private let tenFortyMs: Double = 1_799_971_200_000 + 10 * 3_600_000 + 40 * 60_000

    private func map(
        _ session: Session, number: Int? = 1, name: String? = nil, simulators: [SimulatorDevice] = [], budget: ContextBudget = .default,
        locale: Locale = Locale(identifier: "en_GB"), renaming: Session.Key? = nil, relaunches: AppRelaunches = AppRelaunches()
    ) -> SessionCardViewModel {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return SessionCardPresenter.map(
            session: session,
            inputs: PopoverInputs(
                numbers: number.map { [session.key: $0] } ?? [:], names: name.map { [session.key: $0] } ?? [:], simulators: simulators,
                host: HostModel(majorVersion: 27, minorVersion: 0, availability: .available), budget: budget, now: nowMs, locale: locale,
                calendar: calendar, renaming: renaming, relaunches: relaunches))
    }

    private let simulatorUDID = "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A"

    private func makeSession(
        udid: String? = nil, bundleID: String? = nil, process: String? = "RecipeRemix", contextSize: Int? = nil, lastActivity: Double? = nil,
        endedAt: Double? = nil, requests: [Session.Request] = [], instructionsTokens: Int? = nil, toolDefinitionsTokens: Int? = nil,
        outputFormatTokens: Int? = nil, contextMeasurement: Session.ContextMeasurement? = nil,
        overflow: Session.Overflow? = nil
    ) -> Session {
        Session(
            key: Session.Key(udid: udid, pid: 100, session: "s1"), bundleID: bundleID, process: process, contextSize: contextSize,
            instructionsTokens: instructionsTokens, toolDefinitionsTokens: toolDefinitionsTokens, outputFormatTokens: outputFormatTokens,
            isImplicit: false, startedAt: tenFortyMs, lastActivity: lastActivity ?? nowMs,
            endedAt: endedAt, requests: requests, contextMeasurement: contextMeasurement, overflow: overflow)
    }

    /// 2,618 of 4,096 tokens: 400 of instructions, and a last response of 300.
    private func makeMeasuredSession(
        tokens: Int = 2618, exactness: Event.Exactness = .exact, overflow: Session.Overflow? = nil, instructionsTokens: Int? = 400,
        toolDefinitionsTokens: Int? = nil, outputFormatTokens: Int? = nil
    ) -> Session {
        let usage = Event.TokenUsage(input: tokens - 300, output: 300, total: tokens, exactness: exactness)
        return makeSession(
            contextSize: 4096, requests: [Session.Request(id: "r1", startedAt: nowMs - 2000, completedAt: nowMs - 1000, usage: usage)],
            instructionsTokens: instructionsTokens, toolDefinitionsTokens: toolDefinitionsTokens, outputFormatTokens: outputFormatTokens,
            contextMeasurement: Session.ContextMeasurement(tokens: tokens, exactness: exactness, basis: .request("r1"), timestamp: nowMs - 1000),
            overflow: overflow)
    }
}
