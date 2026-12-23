import BrimCore
import Synchronization
import XCTest

final class MacAppLauncherTests: XCTestCase {
    func test_relaunch_opensTheAppWithTheProbeAndGivesItsPid() async throws {
        let probe = try makeProbe()
        let (sut, system) = makeSUT(probePath: probe)

        let pid = try await sut.relaunch(notes, socketPath: "/tmp/brim/probe.sock", captureText: true, arguments: ["-scenario", "demo"])

        XCTAssertEqual(pid, 4321)
        XCTAssertEqual(
            system.calls,
            [
                .running("com.example.Notes"),
                .open(
                    path: "/build/Notes.app",
                    environment: ["DYLD_INSERT_LIBRARIES": probe, "BRIM_SOCKET": "/tmp/brim/probe.sock", "BRIM_CAPTURE_TEXT": "1"],
                    arguments: ["-scenario", "demo"]),
            ])
    }

    func test_relaunch_leavesTheTextOutUnlessAsked() async throws {
        let (sut, system) = makeSUT(probePath: try makeProbe())

        _ = try await sut.relaunch(notes, socketPath: "/tmp/brim/probe.sock", captureText: false)

        XCTAssertEqual(system.opened.map { $0.environment["BRIM_CAPTURE_TEXT"] }, ["0"])
    }

    func test_relaunch_quitsARunningCopyFirstAndWaitsForIt() async throws {
        let (sut, system) = makeSUT(probePath: try makeProbe(), running: [11], quitsAfterPolls: 3)

        _ = try await sut.relaunch(notes, socketPath: "/tmp/brim/probe.sock", captureText: false)

        XCTAssertEqual(system.calls.filter(\.isQuitting), [.quit(11)])
        XCTAssertEqual(system.waits, Array(repeating: .milliseconds(100), count: 3))
        XCTAssertEqual(system.opened.count, 1)
    }

    func test_relaunch_forcesACopyThatWontQuitInFiveSeconds() async throws {
        let (sut, system) = makeSUT(probePath: try makeProbe(), running: [11], quitsAfterPolls: nil, forceQuitWorks: true)

        _ = try await sut.relaunch(notes, socketPath: "/tmp/brim/probe.sock", captureText: false)

        XCTAssertEqual(system.calls.filter(\.isQuitting), [.quit(11), .forceQuit(11)])
        XCTAssertEqual(system.waits.reduce(.zero, +), .seconds(5))
        XCTAssertEqual(system.opened.count, 1)
    }

    func test_relaunch_failsWhenACopyWontQuitEvenWhenForced() async throws {
        let (sut, system) = makeSUT(probePath: try makeProbe(), running: [11], quitsAfterPolls: nil, forceQuitWorks: false)

        do {
            _ = try await sut.relaunch(notes, socketPath: "/tmp/brim/probe.sock", captureText: false)
            XCTFail("Expected a failure")
        } catch {
            XCTAssertEqual(error as? MacAppLauncher.Failure, .stillRunning(pid: 11))
        }
        XCTAssertEqual(system.opened.count, 0)
    }

    func test_relaunch_failsWhenTheAppQuitsAsItOpens() async throws {
        let (sut, _) = makeSUT(probePath: try makeProbe(), openedPID: -1)

        do {
            _ = try await sut.relaunch(notes, socketPath: "/tmp/brim/probe.sock", captureText: false)
            XCTFail("Expected a failure")
        } catch {
            XCTAssertEqual(error as? MacAppLauncher.Failure, .quitAtLaunch)
        }
    }

    func test_relaunch_refusesBeforeTouchingAnythingWithoutTheProbe() async throws {
        let missing = try makeTemporaryDirectory().appendingPathComponent("libBrimProbe.dylib").path
        for probePath in [nil, missing] {
            let (sut, system) = makeSUT(probePath: probePath, running: [11])

            do {
                _ = try await sut.relaunch(notes, socketPath: "/tmp/brim/probe.sock", captureText: false)
                XCTFail("Expected a failure")
            } catch {
                XCTAssertEqual(error as? MacAppLauncher.Failure, .probeMissing)
            }
            XCTAssertEqual(system.calls, [])
        }
    }

    func test_relaunch_refusesASocketPathTooLongBeforeTouchingAnything() async throws {
        let (sut, system) = makeSUT(probePath: try makeProbe(), running: [11])
        let long = "/" + String(repeating: "s", count: 104)

        do {
            _ = try await sut.relaunch(notes, socketPath: long, captureText: false)
            XCTFail("Expected a failure")
        } catch {
            XCTAssertEqual(error as? MacAppLauncher.Failure, .socketPathTooLong(bytes: 105))
        }
        XCTAssertEqual(system.calls, [])
    }

    // MARK: - Helpers

    private let notes = MacApp(path: "/build/Notes.app", bundleID: "com.example.Notes", isSandboxed: false)

    /// `quitsAfterPolls` is how many waits a running copy takes to quit when asked, never when `nil`.
    private func makeSUT(
        probePath: String?, running: [Int32] = [], quitsAfterPolls: Int? = 0, forceQuitWorks: Bool = true, openedPID: Int32 = 4321
    ) -> (sut: MacAppLauncher, system: SystemSpy) {
        let system = SystemSpy(running: running, quitsAfterPolls: quitsAfterPolls, forceQuitWorks: forceQuitWorks, openedPID: openedPID)
        let sut = MacAppLauncher(
            probePath: probePath,
            system: .init(
                running: system.running, quit: system.quit, forceQuit: system.forceQuit, isRunning: system.isRunning, wait: system.wait,
                open: system.open))
        return (sut, system)
    }

    private func makeProbe() throws -> String {
        let probe = try makeTemporaryDirectory().appendingPathComponent("libBrimProbe.dylib")
        try Data().write(to: probe)
        return probe.path
    }

    private final class SystemSpy: Sendable {
        enum Call: Equatable {
            case running(String)
            case quit(Int32)
            case forceQuit(Int32)
            case open(path: String, environment: [String: String], arguments: [String])

            var isQuitting: Bool {
                switch self {
                case .quit, .forceQuit: true
                default: false
                }
            }
        }

        private struct State {
            var calls: [Call] = []
            var waits: [Duration] = []
            var running: Set<Int32>
            var asked = false
            var pollsSinceAsked = 0
        }

        private let state: Mutex<State>
        private let listed: [Int32]
        private let quitsAfterPolls: Int?
        private let forceQuitWorks: Bool
        private let openedPID: Int32

        init(running: [Int32], quitsAfterPolls: Int?, forceQuitWorks: Bool, openedPID: Int32) {
            state = Mutex(State(running: Set(running)))
            listed = running
            self.quitsAfterPolls = quitsAfterPolls
            self.forceQuitWorks = forceQuitWorks
            self.openedPID = openedPID
        }

        var calls: [Call] { state.withLock { $0.calls } }
        var waits: [Duration] { state.withLock { $0.waits } }
        var opened: [(path: String, environment: [String: String])] {
            calls.compactMap { if case .open(let path, let environment, _) = $0 { (path, environment) } else { nil } }
        }

        func running(_ bundleID: String) -> [Int32] {
            state.withLock { $0.calls.append(.running(bundleID)) }
            return listed
        }

        func quit(_ pid: Int32) {
            state.withLock {
                $0.calls.append(.quit(pid))
                $0.asked = true
                if quitsAfterPolls == 0 { $0.running.remove(pid) }
            }
        }

        func forceQuit(_ pid: Int32) {
            state.withLock {
                $0.calls.append(.forceQuit(pid))
                if forceQuitWorks { $0.running.remove(pid) }
            }
        }

        func isRunning(_ pid: Int32) -> Bool {
            state.withLock { $0.running.contains(pid) }
        }

        func wait(_ duration: Duration) async throws {
            state.withLock {
                $0.waits.append(duration)
                guard $0.asked, let quitsAfterPolls else { return }
                $0.pollsSinceAsked += 1
                if $0.pollsSinceAsked >= quitsAfterPolls { $0.running.removeAll() }
            }
        }

        func open(_ path: String, _ environment: [String: String], _ arguments: [String]) async throws -> Int32 {
            state.withLock { $0.calls.append(.open(path: path, environment: environment, arguments: arguments)) }
            return openedPID
        }
    }
}
