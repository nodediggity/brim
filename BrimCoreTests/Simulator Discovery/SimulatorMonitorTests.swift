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

        let emitted = await emissions(monitor.updates(), until: list)

        XCTAssertEqual(emitted, ["A|Booted", "A|Booted B|Booted", "B|Booted"])
    }

    func test_updates_withBootedOnlyIgnoresDevicesThatArentBooted() async {
        let list = ListStub([
            .success([booted("A"), shutdown("B")]),
            .success([booted("A"), device("B", state: "Booting")]),
            .success([booted("A"), booted("B")]),
            .success([shutdown("A"), booted("B")]),
        ])
        let monitor = SimulatorMonitor(list: list.list, wait: {})

        let emitted = await emissions(monitor.updates(), until: list)

        XCTAssertEqual(emitted, ["A|Booted", "A|Booted B|Booted", "B|Booted"])
    }

    func test_updates_withAllDevicesEmitsAnyStateChange() async {
        let list = ListStub([
            .success([booted("A"), shutdown("B")]),
            .success([booted("A"), device("B", state: "Booting")]),
            .success([booted("A"), device("B", state: "Booting")]),
        ])
        let monitor = SimulatorMonitor(list: list.list, wait: {})

        let emitted = await emissions(monitor.updates(bootedOnly: false), until: list)

        XCTAssertEqual(emitted, ["A|Booted B|Shutdown", "A|Booted B|Booting"])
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

        let emitted = await emissions(monitor.updates(), until: list)

        XCTAssertEqual(emitted, ["A|Booted", "failure", "A|Booted", "failure"])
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

        let cancelled = await eventually { list.sawCancellation }
        XCTAssertTrue(cancelled)
        let calls = list.calls
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(list.calls, calls)
    }

    func test_updates_pollsOnceForEverySubscriber() async {
        let list = ListStub([.success([booted("A")])])
        let monitor = SimulatorMonitor(list: list.list, wait: {})
        let first = monitor.updates()
        _ = await collect(1, from: first)
        _ = await eventually { list.isWaiting }

        let second = await collect(1, from: monitor.updates())

        XCTAssertEqual(second.map(describe), ["A|Booted"], "Expected the latest list at once")
        XCTAssertEqual(list.calls, 2)
        withExtendedLifetime(first) {}
    }

    func test_updates_givesEachSubscriberItsOwnFilter() async {
        let list = ListStub([
            .success([booted("A"), shutdown("B")]),
            .success([booted("A"), device("B", state: "Booting")]),
            .success([booted("A"), booted("B")]),
        ])
        let monitor = SimulatorMonitor(list: list.list, wait: {})
        let bootedOnly = monitor.updates()
        let all = monitor.updates(bootedOnly: false)

        async let bootedEmitted = emissions(bootedOnly, until: list)
        async let allEmitted = emissions(all, until: list)

        let (booted, everything) = await (bootedEmitted, allEmitted)
        XCTAssertEqual(booted, ["A|Booted", "A|Booted B|Booted"])
        XCTAssertEqual(everything, ["A|Booted B|Shutdown", "A|Booted B|Booting", "A|Booted B|Booted"])
    }

    func test_updates_keepsPollingUntilTheLastSubscriberStops() async throws {
        let list = ListStub([.success([booted("A")])])
        let monitor = SimulatorMonitor(list: list.list, wait: {})
        let first = Task { for await _ in monitor.updates() {} }
        let second = Task { for await _ in monitor.updates() {} }
        _ = await eventually { list.isWaiting }

        first.cancel()
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertFalse(list.sawCancellation, "Expected polling to go on for the second subscriber")
        second.cancel()

        await assertEventually { list.sawCancellation }
    }

    func test_updates_aStoppedPollFinishingLateLeavesANewSubscriberAndItsPollAlone() async throws {
        let gate = GatedList(first: [booted("A")], held: [booted("C")], then: [booted("B")])
        let monitor = SimulatorMonitor(list: gate.list, wait: {})
        let first = Task { for await _ in monitor.updates() {} }
        _ = await eventually { gate.isHeld }
        first.cancel()
        try await Task.sleep(for: .milliseconds(50))

        let finished = Mutex(false)
        let received = Mutex<[String]>([])
        let second = Task {
            for await update in monitor.updates() { received.withLock { $0.append(describe(update)) } }
            finished.withLock { $0 = true }
        }
        _ = await eventually { gate.calls == 3 }
        gate.open()
        try await Task.sleep(for: .milliseconds(100))

        XCTAssertFalse(finished.withLock { $0 }, "Expected the new subscriber's stream to go on")
        XCTAssertEqual(received.withLock { $0 }, ["B|Booted"], "Expected nothing from the stopped poll")
        second.cancel()
        await second.value
    }

    // MARK: - Automatic listing

    func test_automatic_readsTheDeviceSetWithoutRunningSimctl() async throws {
        let root = try makeTemporaryDirectory()
        try writeDevicePlist(udid: "4AB3B4F5-1F00-42D4-A17D-480D089EDA41", name: "iPhone Duo", state: 3, in: root)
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
            deviceSet: try missingDirectory(), simctl: simctl, runner: ProcessRunner(), timeout: .milliseconds(100))

        do {
            _ = try await list()
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(
                error as? ProcessRunner.TimedOut,
                ProcessRunner.TimedOut(command: [simctl, "list", "devices", "-j"], timeout: .milliseconds(100)))
        }
    }

    func test_coreSimulator_pointsAtTheUsersDeviceSetAndCoreSimulatorsOwnSimctl() {
        XCTAssertEqual(CoreSimulator.simctl, "/Library/Developer/PrivateFrameworks/CoreSimulator.framework/Versions/A/Resources/bin/simctl")
        XCTAssertEqual(CoreSimulator.deviceSet.path, NSHomeDirectoryForUser(NSUserName())! + "/Library/Developer/CoreSimulator/Devices")
        XCTAssertFalse(CoreSimulator.deviceSet.path.contains("/Library/Containers/"))
    }

    // MARK: - Helpers

    private func device(_ udid: String, state: String) -> SimulatorDevice { makeDevice(udid: udid, state: state) }

    private func booted(_ udid: String) -> SimulatorDevice { makeDevice(udid: udid, state: "Booted") }

    private func shutdown(_ udid: String) -> SimulatorDevice { makeDevice(udid: udid, state: "Shutdown") }


    private func missingDirectory() throws -> URL {
        try makeTemporaryDirectory().appendingPathComponent("missing")
    }

    /// An executable shell script standing in for `simctl`.
    private func makeSimctl(_ body: String) throws -> String {
        try makeExecutableScript(named: "simctl", body: body, in: makeTemporaryDirectory()).path
    }
}

private final class ListStub: Sendable {
    private let results: Mutex<[Result<[SimulatorDevice], AnyError>]>
    private let onCall: @Sendable () -> Void
    private let state = Mutex((calls: 0, isWaiting: false, sawCancellation: false))

    init(_ results: [Result<[SimulatorDevice], AnyError>], onCall: @escaping @Sendable () -> Void = {}) {
        self.results = Mutex(results)
        self.onCall = onCall
    }

    var calls: Int { state.withLock { $0.calls } }
    var sawCancellation: Bool { state.withLock { $0.sawCancellation } }
    /// Whether every scripted result has been given and the list is waiting for more.
    var isWaiting: Bool { state.withLock { $0.isWaiting } }

    /// Gives the scripted results in turn, then waits until cancelled.
    func list() async throws -> [SimulatorDevice] {
        state.withLock { $0.calls += 1 }
        onCall()
        if let next = results.withLock({ $0.isEmpty ? nil : $0.removeFirst() }) {
            return try next.get()
        }
        state.withLock { $0.isWaiting = true }
        do {
            try await Task.sleep(for: .seconds(60))
        } catch {
            state.withLock { $0.sawCancellation = true }
            throw error
        }
        return []
    }
}

/// Gives `first`, then holds the second call until opened, cancelled or not, and gives `held`; the third call gives
/// `then`, and later ones wait until cancelled.
private final class GatedList: Sendable {
    private let first: [SimulatorDevice]
    private let held: [SimulatorDevice]
    private let then: [SimulatorDevice]
    private let state = Mutex((calls: 0, isHeld: false, gate: CheckedContinuation<Void, Never>?.none, isOpen: false))

    init(first: [SimulatorDevice], held: [SimulatorDevice], then: [SimulatorDevice]) {
        self.first = first
        self.held = held
        self.then = then
    }

    var calls: Int { state.withLock { $0.calls } }
    var isHeld: Bool { state.withLock { $0.isHeld } }

    func open() {
        let gate = state.withLock { state in
            state.isOpen = true
            defer { state.gate = nil }
            return state.gate
        }
        gate?.resume()
    }

    func list() async throws -> [SimulatorDevice] {
        let call = state.withLock { $0.calls += 1; return $0.calls }
        switch call {
        case 1:
            return first
        case 2:
            await withCheckedContinuation { continuation in
                let isOpen = state.withLock { state in
                    state.isHeld = true
                    if !state.isOpen { state.gate = continuation }
                    return state.isOpen
                }
                if isOpen { continuation.resume() }
            }
            return held
        case 3:
            return then
        default:
            try await Task.sleep(for: .seconds(60))
            return []
        }
    }
}

private func describe(_ result: Result<[SimulatorDevice], any Error>) -> String {
    switch result {
    case let .success(devices): devices.map { "\($0.udid)|\($0.state)" }.joined(separator: " ")
    case .failure: "failure"
    }
}

/// What the stream emits until the list has given every scripted result: nothing more can come after that.
private func emissions(_ stream: AsyncStream<Result<[SimulatorDevice], any Error>>, until list: ListStub) async -> [String] {
    let emitted = Mutex<[String]>([])
    let consumer = Task {
        for await result in stream {
            emitted.withLock { $0.append(describe(result)) }
        }
    }
    _ = await eventually { list.isWaiting }
    consumer.cancel()
    await consumer.value
    return emitted.withLock { $0 }
}
