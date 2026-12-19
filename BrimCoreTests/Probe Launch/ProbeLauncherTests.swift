import BrimCore
import Synchronization
import XCTest

final class ProbeLauncherTests: XCTestCase {
    func test_relaunch_refusesAnInvalidBundleIDBeforeRunningAnything() async throws {
        let tooLong = String(repeating: "a", count: 256)
        for bundleID in ["", "-app", ".app", "com.example app", "com.example/app", "com.example_app", "com.exämple", tooLong] {
            let (sut, runs) = try makeSUT()

            await assertThrows(
                try await sut.relaunch(bundleID: bundleID, udid: anyUDID(), captureText: false), ProbeLauncher.Failure.invalidBundleID(bundleID))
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

            await assertThrows(
                try await sut.relaunch(bundleID: anyBundleID(), udid: udid, captureText: false), ProbeLauncher.Failure.invalidUDID(udid))
            XCTAssertEqual(runs.count, 0, "Expected nothing run for \(udid)")
        }
    }

    func test_relaunch_refusesAProbeThatIsNotSetOrNotThereBeforeRunningAnything() async throws {
        let missing = try makeTemporaryDirectory().appendingPathComponent("libBrimProbe.dylib").path
        for probePath in [nil, missing] {
            let (sut, runs) = try makeSUT(probePath: .some(probePath))

            await assertThrows(
                try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false), ProbeLauncher.Failure.probeMissing)
            XCTAssertEqual(runs.count, 0)
        }
    }

    func test_relaunch_refusesASocketPathOf104BytesOrMoreBeforeRunningAnything() async throws {
        for (socketPath, bytes) in [("/" + String(repeating: "s", count: 103), 104), ("/" + String(repeating: "é", count: 60), 121)] {
            let (sut, runs) = try makeSUT(socketPath: socketPath)

            await assertThrows(
                try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false),
                ProbeLauncher.Failure.socketPathTooLong(bytes: bytes))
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

        await assertThrows(
            try await makeSUT(probePath: .some(nil), socketPath: longSocket).sut.relaunch(bundleID: "", udid: "booted", captureText: false),
            ProbeLauncher.Failure.invalidBundleID(""))
        await assertThrows(
            try await makeSUT(probePath: .some(nil), socketPath: longSocket).sut.relaunch(
                bundleID: anyBundleID(), udid: "booted", captureText: false), ProbeLauncher.Failure.invalidUDID("booted"))
        await assertThrows(
            try await makeSUT(probePath: .some(nil), socketPath: longSocket).sut.relaunch(
                bundleID: anyBundleID(), udid: anyUDID(), captureText: false), ProbeLauncher.Failure.probeMissing)
    }

    func test_relaunch_launchesTheAppWithTheProbeTerminatingTheRunningOne() async throws {
        let probePath = try makeProbe()
        let (sut, runs) = try makeSUT(probePath: probePath, socketPath: "/tmp/brim/probe.sock")

        _ = try await sut.relaunch(bundleID: "com.example.App", udid: anyUDID(), captureText: false)

        XCTAssertEqual(
            runs.calls,
            [
                Run(
                    executable: CoreSimulator.simctl,
                    arguments: ["launch", "--terminate-running-process", anyUDID(), "com.example.App"],
                    environment: [
                        "SIMCTL_CHILD_DYLD_INSERT_LIBRARIES": probePath, "SIMCTL_CHILD_BRIM_SOCKET": "/tmp/brim/probe.sock",
                        "SIMCTL_CHILD_BRIM_CAPTURE_TEXT": "0",
                    ],
                    timeout: .seconds(30))
            ])
    }

    func test_relaunch_tellsTheProbeWhetherToCaptureText() async throws {
        let (sut, runs) = try makeSUT()

        _ = try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: true)
        _ = try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false)

        XCTAssertEqual(runs.calls.map { $0.environment["SIMCTL_CHILD_BRIM_CAPTURE_TEXT"] }, ["1", "0"])
    }

    func test_relaunch_givesTheAppItsArgumentsAfterItsBundleID() async throws {
        let (sut, runs) = try makeSUT()

        _ = try await sut.relaunch(
            bundleID: "com.example.App", udid: anyUDID(), captureText: false, arguments: ["-scenario", "long chat", "--terminate-running-process"])

        XCTAssertEqual(
            runs.calls.map(\.arguments),
            [
                [
                    "launch", "--terminate-running-process", anyUDID(), "com.example.App", "-scenario", "long chat",
                    "--terminate-running-process",
                ]
            ])
    }

    func test_relaunch_givesThePidOnTheLastLineOfOutput() async throws {
        for output in ["com.example.App: 4242", "com.example.App: 4242\n", "launching\ncom.example.App:  4242 \n\n"] {
            let (sut, _) = try makeSUT(output: .success(Data(output.utf8)))

            let pid = try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false)

            XCTAssertEqual(pid, 4242, "Expected the pid from \(output.debugDescription)")
        }
    }

    func test_relaunch_failsOnOutputWithoutAPid() async throws {
        for output in [
            "", "\n", "com.example.App: 0", "com.example.App: -3", "com.example.App: 42x", "com.example.App 4242", "4242",
            "com.example.App: 4242\nlater",
        ] {
            let (sut, _) = try makeSUT(output: .success(Data(output.utf8)))

            await assertThrows(
                try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false), ProbeLauncher.Failure.unexpectedOutput(output))
        }
    }

    func test_relaunch_givesTheFirst200CharactersOfOutputWithoutAPid() async throws {
        let output = String(repeating: "é", count: 199) + "xy"
        let (sut, _) = try makeSUT(output: .success(Data(output.utf8)))

        await assertThrows(
            try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false),
            ProbeLauncher.Failure.unexpectedOutput(String(repeating: "é", count: 199) + "x"))
    }

    func test_relaunch_passesOnTheRunsFailure() async throws {
        let (sut, _) = try makeSUT(output: .failure(anyError()))

        await assertThrows(try await sut.relaunch(bundleID: anyBundleID(), udid: anyUDID(), captureText: false), anyError())
    }

    // MARK: - Helpers

    /// `probePath` is a bundled probe that exists unless given.
    private func makeSUT(
        probePath: String?? = nil, socketPath: String = "/tmp/brim/probe.sock",
        output: Result<Data, AnyError> = .success(Data("com.example.App: 1\n".utf8))
    ) throws -> (sut: ProbeLauncher, runs: RunSpy) {
        let runs = RunSpy(output: output)
        let probePath = try probePath ?? makeProbe()
        let sut = ProbeLauncher(probePath: probePath, socketPath: socketPath) { try await runs.run($0, $1, environment: $2, timeout: $3) }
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

    private struct Run: Equatable {
        let executable: String
        let arguments: [String]
        let environment: [String: String]
        let timeout: Duration
    }

    private final class RunSpy: Sendable {
        private let output: Result<Data, AnyError>
        private let runs = Mutex<[Run]>([])

        init(output: Result<Data, AnyError>) {
            self.output = output
        }

        var calls: [Run] {
            runs.withLock { $0 }
        }

        var count: Int {
            calls.count
        }

        func run(_ executable: String, _ arguments: [String], environment: [String: String], timeout: Duration) async throws -> Data {
            runs.withLock { $0.append(Run(executable: executable, arguments: arguments, environment: environment, timeout: timeout)) }
            return try output.get()
        }
    }
}
