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

    func test_start_disablesWithTheGuardsReasonAndHooksNothing() {
        let hooks = HooksSpy()

        let status = start(["BRIM_PROBE_DISABLED": "1", "SIMULATOR_RUNTIME_VERSION": "27.1"], hooks: hooks)

        XCTAssertEqual(status, .init(state: .disabled, detail: "BRIM_PROBE_DISABLED=1", runtime: "iOS 27.1"))
        XCTAssertEqual(hooks.rebound, [])
    }

    func test_start_refusesAMajorNewerThanTheTable() {
        let hooks = HooksSpy()

        let status = start(["SIMULATOR_RUNTIME_VERSION": "28.0"], hooks: hooks)

        XCTAssertEqual(status.state, .disabled)
        XCTAssertEqual(status.detail, "iOS 28.0 is newer than the probe's symbol table (newest: 27.0); set BRIM_PROBE_ALLOW_UNTESTED=1 to try it")
        XCTAssertEqual(hooks.rebound, [])
    }

    func test_start_rebindsTheSelectedRuntimesHookedSymbolsInTheBundle() {
        let hooks = HooksSpy()

        _ = start(["SIMULATOR_RUNTIME_VERSION": "27.1"], hooks: hooks)

        XCTAssertEqual(hooks.rebound, [.init(symbols: ["init 27.0 a", "init 27.0 c"], bundlePath: "/apps/Notes.app")])
    }

    func test_start_readsAnUnreadableTableAsNoRuntimesForTheGuards() {
        let hooks = HooksSpy()

        let status = start(["SIMULATOR_RUNTIME_VERSION": "28.0"], table: #"{"schema": 1}"#, hooks: hooks)

        XCTAssertNotEqual(status.state, .disabled)
        XCTAssertEqual(hooks.rebound, [])
    }

    // MARK: - Helpers

    private func start(
        _ environment: [String: String], systemVersion: String = "27.0", table: String = twoRuntimes, hooks: HooksSpy = HooksSpy()
    ) -> ProbeEvent.Status {
        ProbeStartup.start(environment: environment, systemVersion: systemVersion, symbolTable: table, bundlePath: "/apps/Notes.app", hooks: hooks)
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

        private(set) var rebound: [Rebinding] = []

        func rebind(_ symbols: [ProbeSymbolTable.Symbol], inImagesUnder bundlePath: String) {
            rebound.append(.init(symbols: symbols.map(\.name), bundlePath: bundlePath))
        }
    }
}
