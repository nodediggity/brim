import BrimCore
import Foundation
import XCTest

final class SessionListPresenterTests: XCTestCase {
    // MARK: Tiles

    func test_tiles_countTheShownSessionsTheCriticalOnesAndThoseOutOfContext() {
        let sessions = [
            makeSession("ok", tokens: 1000),
            makeSession("critical", tokens: 3600),
            makeSession("over", tokens: 4200),
            makeSession("overflowed", tokens: 1000, overflow: Session.Overflow(timestamp: nowMs)),
        ]

        XCTAssertEqual(
            overview(sessions).tiles,
            [
                SummaryTileViewModel(
                    number: "4", count: 4, caption: "active sessions", isAlert: false, accessibilityLabel: "4 active sessions", selects: nil,
                    isChosen: false,
                    isEnabled: false, accessibilityHint: nil),
                SummaryTileViewModel(
                    number: "1", count: 1, caption: "critical", isAlert: true, accessibilityLabel: "1 critical", selects: .critical, isChosen: false,
                    isEnabled: true, accessibilityHint: "Lists only these sessions"),
                SummaryTileViewModel(
                    number: "2", count: 2, caption: "ran out of context", isAlert: true, accessibilityLabel: "2 ran out of context",
                    selects: .ranOutOfContext,
                    isChosen: false, isEnabled: true, accessibilityHint: "Lists only these sessions"),
            ])
    }

    func test_tiles_withNothingCriticalOrOutOfContextAreNotAlertsOrButtons() {
        let tiles = overview([makeSession("a", tokens: 1000), makeSession("b")]).tiles

        XCTAssertEqual(tiles.map(\.number), ["2", "0", "0"])
        XCTAssertEqual(tiles.map(\.isAlert), [false, false, false])
        XCTAssertEqual(tiles.map(\.isEnabled), [false, false, false])
    }

    func test_tiles_aChosenFilterIsOutlinedAndItOrTheFirstTileListsEverySessionAgain() {
        let sessions = [makeSession("critical", tokens: 3600), makeSession("over", tokens: 4200)]

        let tiles = overview(sessions, filter: .critical).tiles

        XCTAssertEqual(tiles.map(\.number), ["2", "1", "1"], "Expected the counts of every shown session")
        XCTAssertEqual(tiles.map(\.isChosen), [false, true, false])
        XCTAssertEqual(tiles.map(\.selects), [nil, nil, .ranOutOfContext])
        XCTAssertEqual(tiles.map(\.isEnabled), [true, true, true])
        XCTAssertEqual(tiles.map(\.accessibilityHint), ["Lists every session", "Lists every session", "Lists only these sessions"])
    }

    func test_tiles_aChosenFilterStaysAButtonOnceItCountsNone() {
        let tiles = overview([makeSession("ok", tokens: 1000)], filter: .ranOutOfContext).tiles

        XCTAssertEqual(tiles.map(\.isChosen), [false, false, true])
        XCTAssertEqual(tiles.map(\.isEnabled), [true, false, true])
    }

    // MARK: Groups

    func test_groups_keepTheGroupsOrderLeavingOutWhatIsNotListed() {
        let a1 = makeSession("a1", udid: "SIM-A", pid: 1)
        let a2 = makeSession("a2", udid: "SIM-A", pid: 2)
        let unlisted = makeSession("b1", udid: "SIM-B", pid: 3)
        let mac = makeSession("m1", pid: 4)
        let groups = [
            SimulatorGroup(udid: nil, apps: [AppGroup(processID: mac.key.processID, sessions: [mac])]),
            SimulatorGroup(udid: "SIM-B", apps: [AppGroup(processID: unlisted.key.processID, sessions: [unlisted])]),
            SimulatorGroup(
                udid: "SIM-A",
                apps: [
                    AppGroup(processID: a2.key.processID, sessions: [a2]), AppGroup(processID: a1.key.processID, sessions: [a1]),
                ]),
        ]

        let list = SessionListPresenter.overview(sessions: [a1, a2, mac], groups: groups, inputs: inputs()).groups

        XCTAssertEqual(list.map(\.id), ["host", "SIM-A"])
        XCTAssertEqual(list[1].apps.map(\.id), ["SIM-A/2", "SIM-A/1"])
    }

    func test_groups_headerNamesTheSimulatorItsRuntimeAndWhetherItIsShutDown() throws {
        let booted = makeSession("a", udid: "SIM-A")
        let shutDown = makeSession("b", udid: "SIM-B")
        let simulators = [
            makeDevice(udid: "SIM-A", name: "iPhone 17 Pro", state: "Booted"),
            makeDevice(udid: "SIM-B", name: "iPad Air", state: "Shutdown"),
        ]

        let groups = ended([booted, shutDown], inputs: inputs(simulators: simulators))

        XCTAssertEqual(groups[0].title, "IPHONE 17 PRO · IOS 27.1")
        XCTAssertFalse(groups[0].isHost)
        XCTAssertNil(groups[0].state)
        XCTAssertEqual(groups[0].toolTip, "SIM-A")
        XCTAssertEqual(groups[1].title, "IPAD AIR · IOS 27.1")
        XCTAssertEqual(groups[1].state, "shut down")
    }

    func test_groups_headerOfAnUnknownSimulatorOrTheMac() {
        let groups = ended([makeSession("a", udid: "11111111-2222"), makeSession("m")])

        XCTAssertEqual(groups[0].title, "SIMULATOR 11111111")
        XCTAssertNil(groups[0].state)
        XCTAssertEqual(groups[0].toolTip, "11111111-2222")
        XCTAssertEqual(groups[1].title, "HOST")
        XCTAssertTrue(groups[1].isHost)
        XCTAssertEqual(groups[1].toolTip, "This Mac")
    }

    func test_groups_headerNotesARuntimeOffTheHostsVersionOrWithoutTokenCounts() {
        let runtime = SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-26-2")
        let simulators = [makeDevice(udid: "SIM-A", name: "iPhone 16", state: "Booted", runtime: runtime)]

        let groups = ended([makeSession("a", udid: "SIM-A")], inputs: inputs(simulators: simulators))

        XCTAssertEqual(
            groups[0].notes,
            [
                "iOS 26 runtime on a macOS 27 host: the simulator uses the Mac's model, so some features (e.g. tool calling) may fail.",
                "iOS 26.x logs request timing but no token counts.",
            ])
    }

    func test_groups_appCardNamesTheApp() {
        let session = makeSession("a", bundleID: "com.example.RecipeRemix")

        let app = ended([session])[0].apps[0]

        XCTAssertEqual(app.id, "host/100")
        XCTAssertEqual(app.appName, "RecipeRemix")
        XCTAssertEqual(app.avatar, AvatarViewModel(initials: "RR", colorIndex: 4))
    }

    func test_groups_appCardOfAnUnnamedAppNamesItsProcess() {
        let app = ended([makeSession("a", process: nil)])[0].apps[0]

        XCTAssertEqual(app.appName, "pid 100")
        XCTAssertEqual(app.avatar, AvatarViewModel(initials: "P1", colorIndex: 3))
    }

    func test_groups_appCardOffersToRelaunchTheAppWithTheProbe() {
        let session = makeSession("a", udid: simulatorUDID, bundleID: "com.example.RecipeRemix")

        let app = ended([session], inputs: inputs(numbers: numbers([session]), simulators: [bootedSimulator], relaunches: probeReady()))[0].apps[0]

        XCTAssertEqual(
            app.relaunch,
            AppRelaunchViewModel(
                target: AppRelaunchTarget(process: session.key.processID, bundleID: "com.example.RecipeRemix"), state: .available,
                accessibilityLabel: "Relaunch with Probe",
                toolTip: "Relaunch with Probe: terminates the app and launches it again with Brim's probe for per-request detail",
                failure: nil, dismissTitle: "Dismiss"))
    }

    func test_groups_appCardThatCantBeRelaunchedSaysWhy() {
        let app = ended([makeSession("a", bundleID: "com.example.RecipeRemix")])[0].apps[0]

        XCTAssertEqual(app.relaunch.state, .unavailable)
        XCTAssertEqual(app.relaunch.accessibilityLabel, "Relaunch with Probe")
        XCTAssertEqual(app.relaunch.toolTip, "Only simulator apps can be relaunched with the probe.")
        XCTAssertNil(app.relaunch.failure)
    }

    func test_groups_appCardShowsItsRelaunchRunning() {
        let session = makeSession("a", udid: simulatorUDID, bundleID: "com.example.RecipeRemix")
        let relaunches = probeReady(states: [session.key.processID: .running])

        let app = ended([session], inputs: inputs(numbers: numbers([session]), simulators: [bootedSimulator], relaunches: relaunches))[0].apps[0]

        XCTAssertEqual(app.relaunch.state, .running)
        XCTAssertEqual(app.relaunch.accessibilityLabel, "Relaunching with Probe")
        XCTAssertNil(app.relaunch.toolTip)
    }

    func test_groups_appCardShowsAFailedRelaunchWithTheButtonBack() {
        let session = makeSession("a", udid: simulatorUDID, bundleID: "com.example.RecipeRemix")
        let relaunches = probeReady(states: [session.key.processID: .failed(ProbeLauncher.Failure.probeMissing)])

        let app = ended([session], inputs: inputs(numbers: numbers([session]), simulators: [bootedSimulator], relaunches: relaunches))[0].apps[0]

        XCTAssertEqual(app.relaunch.state, .available)
        XCTAssertEqual(app.relaunch.failure, "Relaunch failed: libBrimProbe.dylib isn't in Brim's bundle")
        XCTAssertEqual(app.relaunch.dismissTitle, "Dismiss")
    }

    func test_groups_appCardShowsAFailedRelaunchOfAnAppThatCantBeRelaunchedNow() {
        let session = makeSession("a", udid: simulatorUDID, bundleID: "com.example.RecipeRemix")
        let relaunches = probeReady(states: [session.key.processID: .failed(ProbeLauncher.Failure.probeMissing)])

        let app = ended([session], inputs: inputs(numbers: numbers([session]), simulators: [], relaunches: relaunches))[0].apps[0]

        XCTAssertEqual(app.relaunch.state, .unavailable)
        XCTAssertEqual(app.relaunch.toolTip, "The simulator isn't running.")
        XCTAssertEqual(app.relaunch.failure, "Relaunch failed: libBrimProbe.dylib isn't in Brim's bundle")
    }

    // MARK: Rows

    func test_row_showsTheSessionsTitleLevelCountsAndActivity() {
        let session = makeSession("a", tokens: 2618, requests: 5, lastActivity: nowMs - 180_000)

        let row = ended([session], inputs: inputs(numbers: [session.key: 2]))[0].apps[0].sessions[0]

        XCTAssertEqual(
            row,
            SessionListRowViewModel(
                key: session.key, title: "Session 2 · 10:40",
                glyph: MenuBarPresenter.map(
                    sessions: [session], budget: .default, isPaused: false, sourceProblem: false, locale: Locale(identifier: "en_GB")),
                bar: .fill(2618.0 / 4096), level: .warning, caption: "2,618 / 4,096 · 5 requests", captionCount: 2618,
                captionToolTip: "Exact: reported by the Foundation Models framework.", status: .text("3m ago"), isHighlighted: false,
                menu: [SessionMenuItem(action: .rename, title: "Rename Session…")],
                accessibilityLabel: "Session 2 · 10:40, Context 64%, warning, 2,618 of 4,096 tokens, exact, 5 requests, 3m ago",
                accessibilityHint: "Shows this session"))
    }

    func test_row_ofANamedSessionWithoutCounts() {
        let session = makeSession("a", requests: 1)

        let row = ended([session], inputs: inputs(names: [session.key: "Checkout"]))[0].apps[0].sessions[0]

        XCTAssertEqual(row.title, "Checkout")
        XCTAssertEqual(row.menu.map(\.action), [.rename, .clearName])
        XCTAssertEqual(row.bar, .fill(0))
        XCTAssertEqual(row.caption, "— / 4,096 · 1 request")
        XCTAssertNil(row.captionCount)
        XCTAssertNil(row.captionToolTip)
        XCTAssertEqual(row.accessibilityLabel, "Checkout, Context —, unknown, unknown of 4,096 tokens, 1 request, now")
    }

    func test_row_ofAnOverflowedSessionSaysWhatItNeeded() {
        let session = makeSession("a", tokens: 3000, requests: 3, overflow: Session.Overflow(tokenCount: 4500, timestamp: nowMs))

        let row = ended([session])[0].apps[0].sessions[0]

        XCTAssertEqual(row.bar, .stripes)
        XCTAssertEqual(row.level, .exceeded)
        XCTAssertEqual(row.caption, "Request 3 needed 4,500 · 404 over")
        XCTAssertEqual(row.captionCount, 4500)
        XCTAssertEqual(row.captionToolTip, "Exact: reported by the Foundation Models framework.")
        XCTAssertEqual(
            row.accessibilityLabel, "Session 1 · 10:40, Context 73%, context exceeded, Request 3 needed 4,500 tokens, exact, 404 over, now")
    }

    func test_row_ofASessionWhoseLatestRequestFailedSaysSo() {
        let unmeasured = ended([makeSession("a", requests: 1, latestFailed: true)])[0].apps[0].sessions[0]
        let measured = ended([makeSession("b", tokens: 297, requests: 6, latestFailed: true)])[0].apps[0].sessions[0]

        XCTAssertEqual(unmeasured.caption, "Request 1 failed · — / 4,096")
        XCTAssertEqual(unmeasured.accessibilityLabel, "Session 1 · 10:40, Context —, unknown, Request 1 failed, unknown of 4,096 tokens, now")
        XCTAssertEqual(measured.caption, "Request 6 failed · 297 / 4,096")
        XCTAssertEqual(measured.captionCount, 297)
    }

    func test_row_ofAnOverflowedSessionWithoutRequestsOrOverTheWindow() {
        let within = makeSession("a", overflow: Session.Overflow(tokenCount: 4000, timestamp: nowMs))
        let unknown = makeSession("b", tokens: 3000, requests: 2, overflow: Session.Overflow(timestamp: nowMs))

        let rows = ended([within, unknown])[0].apps[0].sessions

        XCTAssertEqual(rows[0].caption, "Needed 4,000")
        XCTAssertEqual(rows[1].caption, "3,000 / 4,096 · 2 requests")
    }

    func test_row_statusIsRespondingEndedOrTheTimeSince() {
        let responding = makeSession("a", requests: 1, responding: true)
        let ended = makeSession("b", lastActivity: nowMs - 180_000, endedAt: nowMs - 180_000)
        let idle = makeSession("c", lastActivity: nowMs - 900_000)

        let rows = self.ended([responding, ended, idle])[0].apps[0].sessions

        XCTAssertEqual(rows.map(\.status), [.responding("Responding"), .text("ended 3m ago"), .text("15m ago")])
    }

    func test_groups_aFilterListsOnlyTheSessionsItKeepsLeavingOutEmptyGroups() {
        let sessions = [
            makeSession("ok", udid: "SIM-A", tokens: 1000),
            makeSession("critical", udid: "SIM-B", tokens: 3600),
            makeSession("over", udid: "SIM-B", pid: 200, tokens: 4200),
            makeSession("overflowed", udid: "SIM-B", pid: 200, tokens: 1000, overflow: Session.Overflow(timestamp: nowMs)),
        ]

        let critical = overview(sessions, filter: .critical).groups
        let outOfContext = overview(sessions, filter: .ranOutOfContext).groups

        XCTAssertEqual(critical.map(\.id), ["SIM-B"])
        XCTAssertEqual(critical.flatMap(\.apps).flatMap(\.sessions).map(\.key.session), ["critical"])
        XCTAssertEqual(outOfContext.flatMap(\.apps).flatMap(\.sessions).map(\.key.session), ["over", "overflowed"])
    }

    func test_rows_highlightTheMostRecentlyActiveOnTheLiveScreenOnly() {
        let sessions = [makeSession("a"), makeSession("b", lastActivity: nowMs - 1000)]

        let live = overview(sessions).groups[0].apps[0].sessions
        let ended = self.ended(sessions)[0].apps[0].sessions

        XCTAssertEqual(live.map(\.isHighlighted), [true, false])
        XCTAssertEqual(ended.map(\.isHighlighted), [false, false])
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    /// 10:40 UTC.
    private let tenFortyMs: Double = 1_799_971_200_000 + 10 * 3_600_000 + 40 * 60_000

    private let simulatorUDID = "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A"

    private var bootedSimulator: SimulatorDevice {
        makeDevice(udid: simulatorUDID, state: "Booted")
    }

    private func probeReady(states: [ProcessID: ProbeRelaunches.State] = [:]) -> AppRelaunches {
        AppRelaunches(probeServerIsOn: true, probeIsBundled: true, states: states)
    }

    private func inputs(
        numbers: [Session.Key: Int] = [:], names: [Session.Key: String] = [:], simulators: [SimulatorDevice] = [], filter: SessionFilter? = nil,
        relaunches: AppRelaunches = AppRelaunches()
    ) -> PopoverInputs {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return PopoverInputs(
            numbers: numbers, names: names, simulators: simulators,
            host: HostModel(majorVersion: 27, minorVersion: 0, availability: .available), budget: .default, now: nowMs,
            locale: Locale(identifier: "en_GB"), calendar: calendar, filter: filter, relaunches: relaunches)
    }

    private func overview(_ sessions: [Session], filter: SessionFilter? = nil) -> OverviewViewModel {
        SessionListPresenter.overview(sessions: sessions, groups: groups(of: sessions), inputs: inputs(numbers: numbers(sessions), filter: filter))
    }

    private func ended(_ sessions: [Session], inputs: PopoverInputs? = nil) -> [SimulatorGroupViewModel] {
        SessionListPresenter.ended(sessions: sessions, groups: groups(of: sessions), inputs: inputs ?? self.inputs(numbers: numbers(sessions)))
    }

    private func numbers(_ sessions: [Session]) -> [Session.Key: Int] {
        Dictionary(uniqueKeysWithValues: sessions.map { ($0.key, 1) })
    }

    /// One group per simulator, one app per process, in the order given.
    private func groups(of sessions: [Session]) -> [SimulatorGroup] {
        var groups: [SimulatorGroup] = []
        for session in sessions {
            let processID = session.key.processID
            if let g = groups.firstIndex(where: { $0.udid == processID.udid }) {
                if let a = groups[g].apps.firstIndex(where: { $0.processID == processID }) {
                    groups[g].apps[a].sessions.append(session)
                } else {
                    groups[g].apps.append(AppGroup(processID: processID, sessions: [session]))
                }
            } else {
                groups.append(SimulatorGroup(udid: processID.udid, apps: [AppGroup(processID: processID, sessions: [session])]))
            }
        }
        return groups
    }

    private func makeSession(
        _ id: SessionID, udid: String? = nil, pid: Int = 100, bundleID: String? = nil, process: String? = "RecipeRemix", tokens: Int? = nil,
        requests: Int = 0, responding: Bool = false,
        lastActivity: Double? = nil, endedAt: Double? = nil, overflow: Session.Overflow? = nil, latestFailed: Bool = false
    ) -> Session {
        Session(
            key: Session.Key(udid: udid, pid: pid, session: id), bundleID: bundleID, process: process, contextSize: 4096, isImplicit: false,
            startedAt: tenFortyMs, lastActivity: lastActivity ?? nowMs, endedAt: endedAt,
            requests: (0..<requests).map { index in
                var request = Session.Request(
                    id: RequestID(rawValue: "r\(index)"), startedAt: nowMs - 5000 + Double(index), completedAt: responding ? nil : nowMs - 4000)
                request.failed = latestFailed && index == requests - 1
                return request
            },
            contextMeasurement: tokens.map { Session.ContextMeasurement(tokens: $0, exactness: .exact, basis: .request("r1"), timestamp: nowMs) },
            overflow: overflow)
    }
}
