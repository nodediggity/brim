import BrimCore
import Synchronization
import XCTest

final class AppInstallerTests: XCTestCase {
    func test_install_installsTheAppOnTheSimulatorAndGivesItsBundleID() async throws {
        let app = try makeApp(bundleID: "com.example.Chat")
        let (sut, runs) = makeSUT()

        let bundleID = try await sut.install(app: app.path, udid: "SIM-A")

        XCTAssertEqual(bundleID, "com.example.Chat")
        XCTAssertEqual(
            runs.withLock { $0 }, [Run(executable: CoreSimulator.simctl, arguments: ["install", "SIM-A", app.path], timeout: .seconds(120))])
    }

    func test_install_refusesWhatIsNotAnAppBeforeRunningAnything() async throws {
        let folder = try makeTemporaryDirectory()
        let withoutInfo = folder.appending(path: "Empty.app", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: withoutInfo, withIntermediateDirectories: true)
        for path in [folder.appending(path: "Missing.app").path, withoutInfo.path, folder.path] {
            let (sut, runs) = makeSUT()

            do {
                _ = try await sut.install(app: path, udid: "SIM-A")
                XCTFail("Expected \(path) refused")
            } catch {
                XCTAssertEqual(error as? AppInstaller.Failure, .notAnApp(path: path))
            }
            XCTAssertEqual(runs.withLock { $0 }, [], "Expected nothing run for \(path)")
        }
    }

    func test_install_passesOnTheRunsFailure() async throws {
        let app = try makeApp(bundleID: "com.example.Chat")
        let (sut, _) = makeSUT(failure: anyError())

        do {
            _ = try await sut.install(app: app.path, udid: "SIM-A")
            XCTFail("Expected the failure")
        } catch {
            XCTAssertEqual(error as? AnyError, anyError())
        }
    }

    // MARK: - Helpers

    private struct Run: Equatable {
        let executable: String
        let arguments: [String]
        let timeout: Duration
    }

    private func makeSUT(failure: AnyError? = nil) -> (sut: AppInstaller, runs: RunRecord) {
        let runs = RunRecord()
        let sut = AppInstaller { executable, arguments, _, timeout in
            runs.withLock { $0.append(Run(executable: executable, arguments: arguments, timeout: timeout)) }
            if let failure { throw failure }
            return Data()
        }
        return (sut, runs)
    }

    private func makeApp(bundleID: String) throws -> URL {
        let app = try makeTemporaryDirectory().appending(path: "Chat.app", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let info = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": bundleID], format: .binary, options: 0)
        try info.write(to: app.appending(path: "Info.plist"))
        return app
    }

    private final class RunRecord: Sendable {
        private let runs = Mutex<[Run]>([])

        func withLock<Result: Sendable>(_ body: (inout sending [Run]) -> sending Result) -> Result {
            runs.withLock(body)
        }
    }
}
