import BrimProbeCore
import XCTest

final class ProbeGuardTests: XCTestCase {
    func test_decide_proceedsOnARuntimeTheTableCovers() {
        XCTAssertEqual(decide(runtime: "27.0"), .proceed)
        XCTAssertEqual(decide(runtime: "27.1 (24A94232)"), .proceed)
        XCTAssertEqual(decide(runtime: "26.0"), .proceed)
    }

    func test_decide_proceedsWithAnEmptyTable() {
        XCTAssertEqual(ProbeGuard.decide(environment: [:], platform: .iOS, runtime: "28.0", tableRuntimes: []), .proceed)
    }

    func test_decide_disablesWhenAskedBeforeAnythingElse() {
        XCTAssertEqual(decide(["BRIM_PROBE_DISABLED": "1"], runtime: "27.0"), .disable(reason: "BRIM_PROBE_DISABLED=1"))
        XCTAssertEqual(decide(["BRIM_PROBE_DISABLED": "1"], runtime: ""), .disable(reason: "BRIM_PROBE_DISABLED=1"))
    }

    func test_decide_proceedsWhenDisabledIsAnythingButOne() {
        XCTAssertEqual(decide(["BRIM_PROBE_DISABLED": "0"], runtime: "27.0"), .proceed)
        XCTAssertEqual(decide(["BRIM_PROBE_DISABLED": "yes"], runtime: "27.0"), .proceed)
    }

    func test_decide_refusesAMajorNewerThanTheTable() {
        XCTAssertEqual(
            decide(runtime: "28.0"),
            .disable(
                reason: "iOS 28.0 is newer than the probe's symbol table (newest: 27.0); set BRIM_PROBE_ALLOW_UNTESTED=1 to try it"
            ))
    }

    func test_decide_proceedsOnANewerMajorWhenAllowed() {
        XCTAssertEqual(decide(["BRIM_PROBE_ALLOW_UNTESTED": "1"], runtime: "28.0"), .proceed)
    }

    func test_decide_findsTheTablesNewestByItsNumbers() {
        let decision = ProbeGuard.decide(environment: [:], platform: .iOS, runtime: "28.0", tableRuntimes: ["9.0", "27.0", "26.5"])

        XCTAssertEqual(
            decision,
            .disable(
                reason: "iOS 28.0 is newer than the probe's symbol table (newest: 27.0); set BRIM_PROBE_ALLOW_UNTESTED=1 to try it"
            ))
    }

    func test_decide_refusesARuntimeWithoutFoundationModels() {
        XCTAssertEqual(decide(runtime: "25.4"), .disable(reason: "iOS 25.4 has no Foundation Models (needs iOS 26 or later)"))
    }

    func test_decide_namesThePlatformInItsReasons() {
        XCTAssertEqual(
            decide(platform: .macOS, runtime: "25.4"), .disable(reason: "macOS 25.4 has no Foundation Models (needs macOS 26 or later)"))
        XCTAssertEqual(
            decide(platform: .macOS, runtime: "28.0"),
            .disable(
                reason: "macOS 28.0 is newer than the probe's symbol table (newest: 27.0); set BRIM_PROBE_ALLOW_UNTESTED=1 to try it"
            ))
    }

    func test_decide_refusesAVersionWithoutNumbers() {
        XCTAssertEqual(decide(runtime: ""), .disable(reason: #"unknown runtime version """#))
        XCTAssertEqual(decide(runtime: "iOS 27"), .disable(reason: #"unknown runtime version "iOS 27""#))
    }

    // MARK: - Helpers

    private func decide(_ environment: [String: String] = [:], platform: ProbePlatform = .iOS, runtime: String) -> ProbeGuard.Decision {
        ProbeGuard.decide(environment: environment, platform: platform, runtime: runtime, tableRuntimes: ["26.5", "27.0"])
    }
}
