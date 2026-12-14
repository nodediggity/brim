import BrimCore
import Synchronization
import XCTest

final class ProbeLauncherTests: XCTestCase {
    func test_relaunch_refusesAnInvalidBundleIDBeforeRunningAnything() async throws {
        let tooLong = String(repeating: "a", count: 256)
        for bundleID in ["", "-app", ".app", "com.example app", "com.example/app", "com.example_app", "com.exämple", tooLong] {
            let (sut, runs) = try makeSUT()

            await assertThrows(try await sut.relaunch(bundleID: bundleID, udid: anyUDID(), captureText: false), ProbeLauncher.Failure.invalidBundleID(bundleID))
            XCTAssertEqual(runs.count, 0, "Expected nothing run for \(bundleID)")
        }
    }

    func test_relaunch_acceptsABundleIDOfLettersDigitsDotsAndHyphensUpTo255Bytes() async throws {
        for bundleID in ["com.Example.App-2", "a", String(repeating: "a", count: 255)] {
            let (sut, runs) = try makeSUT()

            _ = try? await sut.relaunch(bundleID: bundleID, udid: anyUDID(), captureText: false)

            XCTAssertEqual(runs.count, 1, "Expected \(bundleID) accepted")
        }
    }

    func test_relaunch_refusesAUDIDThatIsNotAUUIDBeforeRunningAnything() async throws {
        for udid in ["", "booted", "3AC75E3C-D6ED-4E8E-B42E"] {
            let (sut, runs) = try makeSUT()

            await assertThrows(try await sut.relaunch(bundleID: anyBundleID(), udid: udid, captureText: false), ProbeLauncher.Failure.invalidUDID(udid))
            XCTAssertEqual(runs.count, 0, "Expected nothing run for \(udid)")
        }
    }

    func test_relaunch_refusesAProbeThatIsNotSetOrNotThereBeforeRunningAnything() async throws {
        let missing = try makeTemporaryDirectory().appendingPathComponent("libBrimProbe.dylib").path
        for probePath in [nil, missing] {
            let (sut, runs) = try makeSUT(probePath: .some(probePath))

            await assertThrows(try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false), ProbeLauncher.Failure.probeMissing)
            XCTAssertEqual(runs.count, 0)
        }
    }

    func test_relaunch_refusesASocketPathOf104BytesOrMoreBeforeRunningAnything() async throws {
        for (socketPath, bytes) in [("/" + String(repeating: "s", count: 103), 104), ("/" + String(repeating: "é", count: 60), 121)] {
            let (sut, runs) = try makeSUT(socketPath: socketPath)

            await assertThrows(try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false), ProbeLauncher.Failure.socketPathTooLong(bytes: bytes))
            XCTAssertEqual(runs.count, 0)
        }
    }

    func test_relaunch_acceptsASocketPathOf103Bytes() async throws {
        let (sut, runs) = try makeSUT(socketPath: "/" + String(repeating: "s", count: 102))

        _ = try? await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false)

        XCTAssertEqual(runs.count, 1)
    }

    func test_relaunch_checksTheBundleIDThenTheUDIDThenTheProbeThenTheSocketPath() async throws {
        let longSocket = "/" + String(repeating: "s", count: 103)

        await assertThrows(try await makeSUT(probePath: .some(nil), socketPath: longSocket).sut.relaunch(bundleID: "", udid: "booted", captureText: false), ProbeLauncher.Failure.invalidBundleID(""))
        await assertThrows(try await makeSUT(probePath: .some(nil), socketPath: longSocket).sut.relaunch(bundleID: anyBundleID(), udid: "booted", captureText: false), ProbeLauncher.Failure.invalidUDID("booted"))
        await assertThrows(try await makeSUT(probePath: .some(nil), socketPath: longSocket).sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false), ProbeLauncher.Failure.probeMissing)
    }

    // MARK: - Helpers

    /// `probePath` is a bundled probe that exists unless given.
    private func makeSUT(probePath: String?? = nil, socketPath: String = "/tmp/brim/probe.sock") throws -> (sut: ProbeLauncher, runs: RunSpy) {
        let runs = RunSpy()
        let sut = ProbeLauncher(probePath: try probePath ?? makeProbe(), socketPath: socketPath) { try await runs.run($0, $1, environment: $2, timeout: $3) }
        return (sut, runs)
    }

    private func makeProbe() throws -> String {
        let probe = try makeTemporaryDirectory().appendingPathComponent("libBrimProbe.dylib")
        try Data().write(to: probe)
        return probe.path
    }

    private func anyBundleID() -> String {
        "com.example.App"
    }

    private func anyUDID() -> String {
        "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A"
    }

    private final class RunSpy: Sendable {
        private let calls = Mutex(0)

        var count: Int {
            calls.withLock { $0 }
        }

        func run(_ executable: String, _ arguments: [String], environment: [String: String], timeout: Duration) async throws -> Data {
            calls.withLock { $0 += 1 }
            return Data()
        }
    }
}
