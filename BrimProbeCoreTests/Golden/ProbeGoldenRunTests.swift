import XCTest

/// The live half, run by `scripts/probe-golden.sh`: compares one run's events with its golden file, or records it.
final class ProbeGoldenRunTests: XCTestCase {
    func test_run_matchesItsGoldenFile() throws {
        let environment = ProcessInfo.processInfo.environment
        guard let path = environment["BRIM_GOLDEN_EVENTS"] else { throw XCTSkip("Run by scripts/probe-golden.sh") }
        let events = URL(fileURLWithPath: path)
        let golden = URL(fileURLWithPath: try XCTUnwrap(environment["BRIM_GOLDEN_FILE"]))
        let run = ProbeGolden.normalize(try GoldenEventFile.read(events))
        XCTAssertFalse(run.isEmpty, "no probe events in \(events.path)")

        if environment["BRIM_GOLDEN_RECORD"] == "1" {
            try GoldenEventFile.write(run, to: golden)
            return
        }
        let differences = ProbeGolden.compare(run, golden: try GoldenEventFile.read(golden))
        XCTAssertEqual(differences, [], "\(golden.lastPathComponent):\n\(differences.joined(separator: "\n"))")
    }
}
