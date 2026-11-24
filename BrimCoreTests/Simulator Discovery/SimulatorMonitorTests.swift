import XCTest
import BrimCore
import Synchronization

final class SimulatorMonitorTests: XCTestCase {
    func test_updates_emitsTheFirstResultAtOnce() async {
        let monitor = SimulatorMonitor(list: ListStub([.success([booted("A")])]).list, wait: {})

        let emitted = await collect(1, from: monitor.updates())

        XCTAssertEqual(emitted.map(describe), ["A|Booted"])
    }

    func test_updates_emitsAgainOnlyWhenADeviceOrItsStateChanges() async {
        let list = ListStub([
            .success([booted("A")]),
            .success([booted("A")]),
            .success([booted("A"), booted("B")]),
            .success([booted("B"), booted("A")]),
            .success([booted("B")]),
        ])
        let monitor = SimulatorMonitor(list: list.list, wait: {})

        let emitted = await collect(4, from: monitor.updates(), timeout: .milliseconds(300))

        XCTAssertEqual(emitted.map(describe), ["A|Booted", "A|Booted B|Booted", "B|Booted"])
    }

    func test_updates_withBootedOnlyIgnoresDevicesThatArentBooted() async {
        let list = ListStub([
            .success([booted("A"), shutdown("B")]),
            .success([booted("A"), device("B", state: "Booting")]),
            .success([booted("A"), booted("B")]),
            .success([shutdown("A"), booted("B")]),
        ])
        let monitor = SimulatorMonitor(list: list.list, wait: {})

        let emitted = await collect(4, from: monitor.updates(), timeout: .milliseconds(300))

        XCTAssertEqual(emitted.map(describe), ["A|Booted", "A|Booted B|Booted", "B|Booted"])
    }

    func test_updates_withAllDevicesEmitsAnyStateChange() async {
        let list = ListStub([
            .success([booted("A"), shutdown("B")]),
            .success([booted("A"), device("B", state: "Booting")]),
            .success([booted("A"), device("B", state: "Booting")]),
        ])
        let monitor = SimulatorMonitor(list: list.list, wait: {})

        let emitted = await collect(3, from: monitor.updates(bootedOnly: false), timeout: .milliseconds(300))

        XCTAssertEqual(emitted.map(describe), ["A|Booted B|Shutdown", "A|Booted B|Booting"])
    }

    func test_updates_emitsOneFailureForARunOfThemThenTheNextSuccess() async {
        let list = ListStub([
            .success([booted("A")]),
            .failure(anyError()),
            .failure(anyError()),
            .success([booted("A")]),
            .success([booted("A")]),
            .failure(anyError()),
        ])
        let monitor = SimulatorMonitor(list: list.list, wait: {})

        let emitted = await collect(5, from: monitor.updates(), timeout: .milliseconds(300))

        XCTAssertEqual(emitted.map(describe), ["A|Booted", "failure", "A|Booted", "failure"])
    }

    func test_updates_waitsAfterEachPoll() async {
        let log = Mutex<[String]>([])
        let list = ListStub([.success([booted("A")]), .failure(anyError()), .success([booted("B")])]) {
            log.withLock { $0.append("list") }
        }
        let monitor = SimulatorMonitor(list: list.list, wait: { log.withLock { $0.append("wait") } })

        _ = await collect(3, from: monitor.updates())

        XCTAssertEqual(Array(log.withLock { $0 }.prefix(5)), ["list", "wait", "list", "wait", "list"])
    }

    func test_updates_stopsPollingWhenTheConsumerStops() async throws {
        let list = ListStub([.success([booted("A")])])
        let monitor = SimulatorMonitor(list: list.list, wait: {})

        _ = await collect(1, from: monitor.updates())
        try await Task.sleep(for: .milliseconds(100))

        XCTAssertTrue(list.sawCancellation)
        let calls = list.calls
        try await Task.sleep(for: .milliseconds(100))
        XCTAssertEqual(list.calls, calls)
    }

    // MARK: - Automatic listing

    func test_automatic_readsTheDeviceSetWithoutRunningSimctl() async throws {
        let root = try makeTemporaryDirectory()
        let udid = "4AB3B4F5-1F00-42D4-A17D-480D089EDA41"
        try FileManager.default.createDirectory(at: root.appendingPathComponent(udid), withIntermediateDirectories: true)
        try PropertyListSerialization.data(
            fromPropertyList: ["UDID": udid, "name": "iPhone Duo", "state": 3, "runtime": "com.apple.CoreSimulator.SimRuntime.iOS-27-1"],
            format: .binary, options: 0
        ).write(to: root.appendingPathComponent(udid).appendingPathComponent("device.plist"))
        let list = SimulatorMonitor.automatic(deviceSet: root, simctl: "/nonexistent/simctl", runner: ProcessRunner())

        let devices = try await list()

        XCTAssertEqual(devices.map(\.name), ["iPhone Duo"])
    }

    func test_automatic_fallsBackToSimctlWhenTheDeviceSetCantBeListed() async throws {
        let simctl = try makeSimctl(#"""
        [ "$*" = "list devices -j" ] || exit 9
        printf '%s' '{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-27-1":[{"udid":"u","name":"From simctl","state":"Booted"}]}}'
        """#)
        let list = SimulatorMonitor.automatic(deviceSet: try missingDirectory(), simctl: simctl, runner: ProcessRunner())

        let devices = try await list()

        XCTAssertEqual(devices.map(\.name), ["From simctl"])
    }

    func test_automatic_throwsWhenSimctlFails() async throws {
        let simctl = try makeSimctl("echo 'no simulators' >&2; exit 2")
        let list = SimulatorMonitor.automatic(deviceSet: try missingDirectory(), simctl: simctl, runner: ProcessRunner())

        do {
            _ = try await list()
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(
                error as? ProcessRunner.NonZeroExit,
                ProcessRunner.NonZeroExit(command: [simctl, "list", "devices", "-j"], status: 2, endedBySignal: false, standardError: "no simulators\n"))
        }
    }

    func test_automatic_throwsWhenSimctlsOutputIsMalformed() async throws {
        let simctl = try makeSimctl("printf 'not json'")
        let list = SimulatorMonitor.automatic(deviceSet: try missingDirectory(), simctl: simctl, runner: ProcessRunner())

        do {
            _ = try await list()
            XCTFail("Expected an error")
        } catch {
            XCTAssertTrue(error is DecodingError, "\(error)")
        }
    }

    func test_automatic_givesUpOnSimctlAtTheTimeout() async throws {
        let simctl = try makeSimctl("exec sleep 5")
        let list = SimulatorMonitor.automatic(
            deviceSet: try missingDirectory(), simctl: simctl, runner: ProcessRunner(), timeout: .milliseconds(300))

        do {
            _ = try await list()
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(
                error as? ProcessRunner.TimedOut,
                ProcessRunner.TimedOut(command: [simctl, "list", "devices", "-j"], timeout: .milliseconds(300)))
        }
    }

    func test_coreSimulator_pointsAtTheUsersDeviceSetAndCoreSimulatorsOwnSimctl() {
        XCTAssertEqual(CoreSimulator.simctl, "/Library/Developer/PrivateFrameworks/CoreSimulator.framework/Versions/A/Resources/bin/simctl")
        XCTAssertEqual(CoreSimulator.deviceSet.path, NSHomeDirectoryForUser(NSUserName())! + "/Library/Developer/CoreSimulator/Devices")
        XCTAssertFalse(CoreSimulator.deviceSet.path.contains("/Library/Containers/"))
    }

    // MARK: - Helpers

    private final class ListStub: Sendable {
        private let results: Mutex<[Result<[SimulatorDevice], AnyError>]>
        private let onCall: @Sendable () -> Void
        private let state = Mutex((calls: 0, sawCancellation: false))

        init(_ results: [Result<[SimulatorDevice], AnyError>], onCall: @escaping @Sendable () -> Void = {}) {
            self.results = Mutex(results)
            self.onCall = onCall
        }

        var calls: Int { state.withLock { $0.calls } }
        var sawCancellation: Bool { state.withLock { $0.sawCancellation } }

        /// Gives the scripted results in turn, then waits until cancelled.
        func list() async throws -> [SimulatorDevice] {
            state.withLock { $0.calls += 1 }
            onCall()
            if let next = results.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) {
                return try next.get()
            }
            do {
                try await Task.sleep(for: .seconds(60))
            } catch {
                state.withLock { $0.sawCancellation = true }
                throw error
            }
            return []
        }
    }

    private func device(_ udid: String, state: String) -> SimulatorDevice {
        SimulatorDevice(
            udid: udid, name: "Device \(udid)", state: state, isAvailable: true, deviceTypeIdentifier: nil,
            runtime: SimulatorRuntime(identifier: "com.apple.CoreSimulator.SimRuntime.iOS-27-1"))
    }

    private func booted(_ udid: String) -> SimulatorDevice { device(udid, state: "Booted") }

    private func shutdown(_ udid: String) -> SimulatorDevice { device(udid, state: "Shutdown") }

    private func describe(_ result: Result<[SimulatorDevice], any Error>) -> String {
        switch result {
        case let .success(devices): devices.map { "\($0.udid)|\($0.state)" }.joined(separator: " ")
        case .failure: "failure"
        }
    }

    private func missingDirectory() throws -> URL {
        try makeTemporaryDirectory().appendingPathComponent("missing")
    }

    /// An executable shell script standing in for `simctl`.
    private func makeSimctl(_ body: String) throws -> String {
        let url = try makeTemporaryDirectory().appendingPathComponent("simctl")
        try Data("#!/bin/sh\n\(body)\n".utf8).write(to: url)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: url.path)
        return url.path
    }
}
