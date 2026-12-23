import BrimProbeCore
import XCTest

final class ProbeStartupTests: XCTestCase {
    func test_start_takesTheRuntimeFromTheSimulator() {
        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.1"], systemVersion: "26.0")

        XCTAssertEqual(status.runtime, "iOS 27.1")
    }

    func test_start_takesTheSystemsVersionWithoutTheSimulatorsVariable() {
        XCTAssertEqual(start([:], systemVersion: "26.5").runtime, "iOS 26.5")
        XCTAssertEqual(start(["SIMULATOR_RUNTIME_VERSION": ""], systemVersion: "26.5").runtime, "iOS 26.5")
    }

    func test_start_namesThePlatformItRunsOn() {
        XCTAssertEqual(start([:], platform: .macOS, systemVersion: "27.0").runtime, "macOS 27.0")
        XCTAssertEqual(start([:], platform: .iOS, systemVersion: "27.0").runtime, "iOS 27.0")
    }

    func test_start_namesThePlatformWhenAGuardDisablesIt() {
        let status = start(["BRIM_PROBE_DISABLED": "1"], platform: .macOS, systemVersion: "27.1")

        XCTAssertEqual(status, .init(state: .disabled, detail: "BRIM_PROBE_DISABLED=1", runtime: "macOS 27.1"))
    }

    func test_start_disablesWithTheGuardsReasonAndHooksNothing() {
        let hooks = HooksSpy()

        let status = start(["BRIM_PROBE_DISABLED": "1", "SIMULATOR_RUNTIME_VERSION": "27.1"], hooks: hooks)

        XCTAssertEqual(status, .init(state: .disabled, detail: "BRIM_PROBE_DISABLED=1", runtime: "iOS 27.1"))
        XCTAssertEqual(hooks.rebound, [])
        XCTAssertEqual(hooks.throwHookInstalls, 0)
    }

    func test_start_rebindsTheSelectedRuntimesHookedSymbolsInTheBundle() {
        let hooks = HooksSpy()

        _ = start(["SIMULATOR_RUNTIME_VERSION": "27.1"], hooks: hooks)

        XCTAssertEqual(hooks.rebound, [.init(symbols: ["init 27.0 a", "init 27.0 c"], bundlePath: "/apps/Notes.app")])
    }

    func test_start_rebindsNoMoreSymbolsThanThereAreSlots() {
        let hooks = HooksSpy(slotCount: 1)

        _ = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: hooks)

        XCTAssertEqual(hooks.rebound.map(\.symbols), [["init 27.0 a"]])
    }

    func test_start_isHookedNamingWhatWasPatchedWithItsTable() {
        XCTAssertEqual(
            start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: HooksSpy(rebindings: [.patched(pointers: 2), .patched(pointers: 1)])),
            .init(state: .hooked, detail: "init 27.0 a, init 27.0 c (table 27.0)", runtime: "iOS 27.0"))
    }

    func test_start_leavesOutOfWhatItNamesASymbolWithNothingPatched() {
        XCTAssertEqual(
            start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: HooksSpy(rebindings: [.patched(pointers: 0), .patched(pointers: 1)])).detail,
            "init 27.0 c (table 27.0)")
    }

    func test_start_namesTheEntryUsedForAnotherRuntime() {
        XCTAssertEqual(start(["SIMULATOR_RUNTIME_VERSION": "27.1"]).detail, "init 27.0 a, init 27.0 c (table 27.0 used for 27.1)")
        XCTAssertEqual(start(["SIMULATOR_RUNTIME_VERSION": "27.4 (24E5)"]).detail, "init 27.0 a, init 27.0 c (table 27.0 used for 27.4 (24E5))")
    }

    func test_start_isDegradedWhenASymbolIsntFound() {
        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: HooksSpy(rebindings: [.notFound, .patched(pointers: 1)]))

        XCTAssertEqual(status, .init(state: .degraded, detail: "symbol not found: init 27.0 a (table 27.0)", runtime: "iOS 27.0"))
    }

    func test_start_isDegradedWhenASymbolIsRefused() {
        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: HooksSpy(rebindings: [.patched(pointers: 1), .refused]))

        XCTAssertEqual(status, .init(state: .degraded, detail: "not hooked: init 27.0 c (table 27.0)", runtime: "iOS 27.0"))
    }

    func test_start_namesASymbolNotFoundBeforeOneRefused() {
        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: HooksSpy(rebindings: [.refused, .notFound]))

        XCTAssertEqual(status.detail, "symbol not found: init 27.0 c (table 27.0)")
    }

    func test_start_isDegradedWhenNothingWasPatched() {
        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: HooksSpy(rebindings: [.patched(pointers: 0), .patched(pointers: 0)]))

        XCTAssertEqual(status.state, .degraded)
        XCTAssertEqual(status.detail, "no LanguageModelSession initialiser imports found in the app (table 27.0)")
    }

    func test_start_isDegradedWithATableWithoutRuntimes() {
        let hooks = HooksSpy()

        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], table: #"{"schema": 2, "runtimes": []}"#, hooks: hooks)

        XCTAssertEqual(status, .init(state: .degraded, detail: "the symbol table has no runtimes", runtime: "iOS 27.0"))
        XCTAssertEqual(hooks.rebound, [])
    }

    func test_start_isDegradedWithAnUnreadableTable() {
        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], table: #"{"schema": 1}"#)

        XCTAssertEqual(
            status, .init(state: .degraded, detail: "unreadable symbol table: symbol table schema 1 (this build reads 2)", runtime: "iOS 27.0"))
    }

    func test_start_installsTheErrorHook() {
        let hooks = HooksSpy()

        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: hooks)

        XCTAssertEqual(hooks.throwHookInstalls, 1)
        XCTAssertEqual(status.state, .hooked)
    }

    func test_start_isDegradedWhenTheErrorHookWontGoIn() {
        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: HooksSpy(installsThrowHook: false))

        XCTAssertEqual(
            status,
            .init(
                state: .degraded,
                detail: "init 27.0 a, init 27.0 c (table 27.0); overflow reporting off: the Swift runtime has no usable _swift_willThrow",
                runtime: "iOS 27.0"))
    }

    func test_start_leavesTheErrorHookOutWhenAskedTo() {
        let hooks = HooksSpy(installsThrowHook: false)

        let status = start(["SIMULATOR_RUNTIME_VERSION": "27.0", "BRIM_PROBE_THROW_HOOK": "0"], hooks: hooks)

        XCTAssertEqual(hooks.throwHookInstalls, 0)
        XCTAssertEqual(status.state, .hooked)
    }

    func test_start_installsTheErrorHookWhenItsVariableIsAnythingButZero() {
        let hooks = HooksSpy()

        _ = start(["SIMULATOR_RUNTIME_VERSION": "27.0", "BRIM_PROBE_THROW_HOOK": "1"], hooks: hooks)

        XCTAssertEqual(hooks.throwHookInstalls, 1)
    }

    func test_start_readsAnUnreadableTableAsNoRuntimesForTheGuards() {
        let hooks = HooksSpy()

        let status = start(["SIMULATOR_RUNTIME_VERSION": "28.0"], table: #"{"schema": 1}"#, hooks: hooks)

        XCTAssertNotEqual(status.state, .disabled)
        XCTAssertEqual(hooks.rebound, [])
    }

    func test_start_logsTheGuardsReasonWhenDisabled() {
        let log = LogSpy()

        _ = start(["BRIM_PROBE_DISABLED": "1"], log: log)

        XCTAssertEqual(log.lines, ["Brim probe disabled: BRIM_PROBE_DISABLED=1"])
    }

    func test_start_logsThePointersPatchedForEachSymbol() {
        let log = LogSpy()

        _ = start(["SIMULATOR_RUNTIME_VERSION": "27.0"], hooks: HooksSpy(rebindings: [.patched(pointers: 2), .notFound]), log: log)

        XCTAssertEqual(log.lines, ["rebind init 27.0 a: 2 pointer(s)", "rebind init 27.0 c: 0 pointer(s)"])
    }

    func test_start_logsThatTheErrorHookIsOffWhenAskedTo() {
        let log = LogSpy()

        _ = start(
            ["SIMULATOR_RUNTIME_VERSION": "27.0", "BRIM_PROBE_THROW_HOOK": "0"], hooks: HooksSpy(rebindings: [.patched(pointers: 1)]), log: log)

        XCTAssertEqual(log.lines, ["rebind init 27.0 a: 1 pointer(s)", "throw hook off (BRIM_PROBE_THROW_HOOK=0): overflows aren't reported"])
    }

    func test_start_leavesTheErrorHookOutWhenTheTableHasNoRuntimesToCheckAgainst() {
        let hooks = HooksSpy()

        _ = start(["SIMULATOR_RUNTIME_VERSION": "28.0"], table: #"{"schema": 2, "runtimes": []}"#, hooks: hooks)
        _ = start(["SIMULATOR_RUNTIME_VERSION": "28.0"], table: #"{"schema": 1}"#, hooks: hooks)

        XCTAssertEqual(hooks.throwHookInstalls, 0)
    }

    // MARK: - Helpers

    private func start(
        _ environment: [String: String], platform: ProbePlatform = .iOS, systemVersion: String = "27.0", table: String = twoRuntimes,
        hooks: HooksSpy = HooksSpy(),
        log: LogSpy = LogSpy()
    ) -> ProbeEvent.Status {
        ProbeStartup.start(
            environment: environment, platform: platform, systemVersion: systemVersion, symbolTable: table, bundlePath: "/apps/Notes.app",
            hooks: hooks, log: log
        )
    }

    private static let twoRuntimes = """
        {"schema": 2, "runtimes": [
          {"runtime": "26.5", "symbols": [\(symbol("init 26.5 a", hook: true))]},
          {"runtime": "27.0", "symbols": [\(symbol("init 27.0 a", hook: true)), \(symbol("init 27.0 b", hook: false)), \(symbol("init 27.0 c", hook: true))]}
        ]}
        """

    private static func symbol(_ name: String, hook: Bool) -> String {
        #"{"name": "\#(name)", "mangled": "$s\#(name.filter(\.isLetter))fC", "generic": false, "throws": false, "hook": \#(hook)}"#
    }

    private final class HooksSpy: ProbeHooks {
        struct Rebinding: Equatable {
            var symbols: [String]
            var bundlePath: String
        }

        let slotCount: Int
        private let rebindings: [ProbeRebinding]?
        private let installsThrowHook: Bool
        private(set) var rebound: [Rebinding] = []
        private(set) var throwHookInstalls = 0

        init(slotCount: Int = 8, rebindings: [ProbeRebinding]? = nil, installsThrowHook: Bool = true) {
            self.slotCount = slotCount
            self.rebindings = rebindings
            self.installsThrowHook = installsThrowHook
        }

        func rebind(_ symbols: [ProbeSymbolTable.Symbol], inImagesUnder bundlePath: String) -> [ProbeRebinding] {
            rebound.append(.init(symbols: symbols.map(\.name), bundlePath: bundlePath))
            return rebindings ?? symbols.map { _ in .patched(pointers: 1) }
        }

        func installThrowHook() -> Bool {
            throwHookInstalls += 1
            return installsThrowHook
        }
    }
}
