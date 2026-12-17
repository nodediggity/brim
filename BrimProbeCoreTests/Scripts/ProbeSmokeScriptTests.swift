import XCTest

final class ProbeSmokeScriptTests: XCTestCase {
    func test_script_showsItsUsageForArgumentsItCantRun() throws {
        for arguments in [[], ["UDID", "extra"], ["--quick"]] {
            let result = try runScript(arguments)

            XCTAssertEqual(result.status, 64, "\(arguments)")
            XCTAssertTrue(result.errors.hasPrefix("Launches BrimDemo with the probe on a simulator"), "\(arguments): \(result.errors)")
        }
    }

    func test_script_refusesAnUnknownSimulator() throws {
        let result = try runScript(["00000000-0000-0000-0000-000000000000"])

        XCTAssertEqual(result.status, 1)
        // Before it, xcrun can warn about the simctl it finds, as on GitHub's machines.
        XCTAssertEqual(result.errors.split(separator: "\n").last, "error: no iOS simulator 00000000-0000-0000-0000-000000000000")
    }

    func test_script_givesUpOnASimulatorThatDoesntBoot_sayingSo() throws {
        let udid = "11111111-1111-1111-1111-111111111111"
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("smoke-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: folder) }
        let xcrun = folder.appendingPathComponent("xcrun")
        try """
        #!/bin/bash
        case "$2" in
          list) echo '{"devices": {"com.apple.CoreSimulator.SimRuntime.iOS-27-0": [{"udid": "\(udid)"}]}}' ;;
          bootstatus) sleep 30 ;;
        esac
        """.write(to: xcrun, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: xcrun.path)
        let path = "\(folder.path):\(ProcessInfo.processInfo.environment["PATH"] ?? "/usr/bin:/bin")"
        let started = ContinuousClock.now

        let result = try runRepositoryScript(
            "scripts/probe-smoke.sh", [udid], environment: ["PATH": path, "PROBE_SMOKE_BOOT_SECONDS": "1"])

        XCTAssertEqual(result.status, 1)
        XCTAssertEqual(result.errors.split(separator: "\n").last, "error: \(udid) didn't boot within 1 s")
        XCTAssertLessThan(ContinuousClock.now - started, .seconds(10))
    }

    // MARK: - Helpers

    private func runScript(_ arguments: [String]) throws -> (status: Int32, errors: String) {
        try runRepositoryScript("scripts/probe-smoke.sh", arguments)
    }
}
