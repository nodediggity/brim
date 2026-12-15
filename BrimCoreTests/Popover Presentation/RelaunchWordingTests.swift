import BrimCore
import XCTest

final class RelaunchWordingTests: XCTestCase {
    func test_unavailable_saysWhyTheAppCantBeRelaunched() {
        XCTAssertEqual(unavailable(.notOnASimulator), "Only simulator apps can be relaunched with the probe.")
        XCTAssertEqual(unavailable(.bundleIDUnknown), "The app's bundle identifier isn't known yet.")
        XCTAssertEqual(unavailable(.simulatorNotRunning), "The simulator isn't running.")
        XCTAssertEqual(unavailable(.probeServerOff), "The probe server is off (BRIM_PROBE_SERVER=0).")
        XCTAssertEqual(unavailable(.probeNotBundled), "The probe isn't bundled with this build of Brim.")
    }

    func test_failure_saysWhatTheLauncherRefused() {
        XCTAssertEqual(failure(ProbeLauncher.Failure.invalidBundleID("-app")), "Relaunch failed: \"-app\" isn't a valid bundle identifier")
        XCTAssertEqual(failure(ProbeLauncher.Failure.invalidUDID("booted")), "Relaunch failed: \"booted\" isn't a simulator UDID")
        XCTAssertEqual(failure(ProbeLauncher.Failure.probeMissing), "Relaunch failed: libBrimProbe.dylib isn't in Brim's bundle")
        XCTAssertEqual(
            failure(ProbeLauncher.Failure.socketPathTooLong(bytes: 121)),
            "Relaunch failed: the probe socket path is 121 bytes; Unix sockets allow fewer than 104")
        XCTAssertEqual(
            failure(ProbeLauncher.Failure.unexpectedOutput("Launching…")), "Relaunch failed: unexpected simctl output: Launching…")
    }

    func test_failure_saysHowSimctlFailed() {
        let command = ["/bin/simctl", "launch", "--terminate-running-process", "UDID", "com.example.App"]

        XCTAssertEqual(
            failure(ProcessRunner.NonZeroExit(command: command, status: 149, endedBySignal: false, standardError: "")),
            "Relaunch failed: /bin/simctl launch --terminate-running-process UDID com.example.App exited with status 149")
        XCTAssertEqual(
            failure(ProcessRunner.NonZeroExit(command: command, status: 9, endedBySignal: true, standardError: "")),
            "Relaunch failed: /bin/simctl launch --terminate-running-process UDID com.example.App was ended by signal 9")
        XCTAssertEqual(
            failure(ProcessRunner.TimedOut(command: command, timeout: .seconds(30))), "Relaunch failed: simctl launch didn't finish within 30 s")
    }

    func test_failure_ofAnotherErrorGivesItsDescription() {
        XCTAssertEqual(failure(DescribedError()), "Relaunch failed: the device is busy")
    }

    // MARK: - Helpers

    private func unavailable(_ reason: RelaunchUnavailable) -> String {
        RelaunchWording.unavailable(reason, locale: Locale(identifier: "en_GB"))
    }

    private func failure(_ error: any Error) -> String {
        RelaunchWording.failure(error, locale: Locale(identifier: "en_GB"))
    }

    private struct DescribedError: LocalizedError {
        var errorDescription: String? { "the device is busy" }
    }
}
