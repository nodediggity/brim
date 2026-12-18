import BrimCore
import Synchronization
import XCTest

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
        let monitor = SimulatorMonitor(list: list.list, wait: list.endingAfterTheScript)

        let emitted = await emissions(monitor.updates())

        XCTAssertEqual(emitted, ["A|Booted", "A|Booted B|Booted", "B|Booted"])
    }

    func test_updates_withBootedOnlyIgnoresDevicesThatArentBooted() async {
        let list = ListStub([
            .success([booted("A"), shutdown("B")]),
            .success([booted("A"), device("B", state: "Booting")]),
            .success([booted("A"), booted("B")]),
            .success([shutdown("A"), booted("B")]),
        ])
        let monitor = SimulatorMonitor(list: list.list, wait: list.endingAfterTheScript)

        let emitted = await emissions(monitor.updates())

        XCTAssertEqual(emitted, ["A|Booted", "A|Booted B|Booted", "B|Booted"])
    }

    func test_updates_withAllDevicesEmitsAnyStateChange() async {
        let list = ListStub([
            .success([booted("A"), shutdown("B")]),
            .success([booted("A"), device("B", state: "Booting")]),
            .success([booted("A"), device("B", state: "Booting")]),
        ])
        let monitor = SimulatorMonitor(list: list.list, wait: list.endingAfterTheScript)

        let emitted = await emissions(monitor.updates(bootedOnly: false))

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
        let monitor = SimulatorMonitor(list: list.list, wait: list.endingAfterTheScript)

        let emitted = await emissions(monitor.updates())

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

    func test_updates_stopsPollingWhenTheConsumerStops() async {
        let list = ListStub([.success([booted("A")])])
        let monitor = SimulatorMonitor(list: list.list, wait: {})

        _ = await collect(1, from: monitor.updates())

        await list.waitUntilCancelled()
        XCTAssertEqual(list.calls, 2, "Expected the poll ended while it waited for its second list")
    }

    func test_updates_pollsOnceForEverySubscriber() async {
        let list = ListStub([.success([booted("A")])])
        let monitor = SimulatorMonitor(list: list.list, wait: {})
        let first = monitor.updates()
        _ = await collect(1, from: first)
        await list.waitUntilWaiting()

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
        let monitor = SimulatorMonitor(list: list.list, wait: list.endingAfterTheScript)
        let bootedOnly = monitor.updates()
        let all = monitor.updates(bootedOnly: false)

        async let bootedEmitted = emissions(bootedOnly)
        async let allEmitted = emissions(all)

        let (booted, everything) = await (bootedEmitted, allEmitted)
        XCTAssertEqual(booted, ["A|Booted", "A|Booted B|Booted"])
        XCTAssertEqual(everything, ["A|Booted B|Shutdown", "A|Booted B|Booting", "A|Booted B|Booted"])
    }

    func test_updates_keepsPollingUntilTheLastSubscriberStops() async {
        let list = ListStub([.success([booted("A")])])
        let monitor = SimulatorMonitor(list: list.list, wait: {})
        let subscribed = SpyRecord(0)
        let first = Task { for await _ in monitor.updates() { subscribed.update { $0 += 1 } } }
        let second = Task { for await _ in monitor.updates() { subscribed.update { $0 += 1 } } }
        await subscribed.wait(until: { $0 == 2 })
        await list.waitUntilWaiting()

        first.cancel()
        await first.value

        XCTAssertFalse(list.sawCancellation, "Expected polling to go on for the second subscriber")
        second.cancel()
        await list.waitUntilCancelled()
    }

    func test_updates_aStoppedPollFinishingLateLeavesANewSubscriberAndItsPollAlone() async {
        let gate = GatedList(first: [booted("A")], held: [booted("C")], then: [booted("B")])
        let monitor = SimulatorMonitor(list: gate.list, wait: gate.wait)
        let first = Task { for await _ in monitor.updates() {} }
        await gate.waitUntilHeld()
        first.cancel()
        await first.value

        let received = SpyRecord<(updates: [String], finished: Bool)>(([], false))
        let second = Task {
            for await update in monitor.updates() { received.update { $0.updates.append(describe(update)) } }
            received.update { $0.finished = true }
        }
        await gate.waitUntilListed(4)
        gate.open()
        await gate.waitUntilWaited(3)

        XCTAssertFalse(received.value.finished, "Expected the new subscriber's stream to go on")
        XCTAssertEqual(received.value.updates, ["B|Booted"], "Expected nothing from the stopped poll")
        second.cancel()
        await second.value
    }

    // MARK: - Automatic listing

    func test_automatic_readsTheDeviceSetWithoutRunningSimctl() async throws {
        let root = try makeTemporaryDirectory()
        try writeDevicePlist(udid: "4AB3B4F5-1F00-42D4-A17D-480D089EDA41", name: "iPhone Duo", state: 3, in: root)
        let list = SimulatorMonitor.automatic(deviceSet: root) { _, _ in
            XCTFail("ran simctl")
            return Data()
        }

        let devices = try await list()

        XCTAssertEqual(devices.map(\.name), ["iPhone Duo"])
    }

    func test_automatic_fallsBackToSimctlWhenTheDeviceSetCantBeListed() async throws {
        let list = SimulatorMonitor.automatic(deviceSet: try missingDirectory(), simctl: "/bin/simctl") { executable, arguments in
            XCTAssertEqual([executable] + arguments, ["/bin/simctl", "list", "devices", "-j"])
            return Data(#"{"devices":{"com.apple.CoreSimulator.SimRuntime.iOS-27-1":[{"udid":"u","name":"From simctl","state":"Booted"}]}}"#.utf8)
        }

        let devices = try await list()

        XCTAssertEqual(devices.map(\.name), ["From simctl"])
    }

    func test_automatic_throwsWhenSimctlFails() async throws {
        let list = SimulatorMonitor.automatic(deviceSet: try missingDirectory()) { _, _ in throw anyError() }

        do {
            _ = try await list()
            XCTFail("Expected an error")
        } catch {
            XCTAssertEqual(error as? AnyError, anyError())
        }
    }

    func test_automatic_throwsWhenSimctlsOutputIsMalformed() async throws {
        let list = SimulatorMonitor.automatic(deviceSet: try missingDirectory()) { _, _ in Data("not json".utf8) }

        do {
            _ = try await list()
            XCTFail("Expected an error")
        } catch {
            XCTAssertTrue(error is DecodingError, "\(error)")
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
}

/// Gives the scripted results in turn, then waits until cancelled.
private final class ListStub: Sendable {
    private struct State {
        var results: [Result<[SimulatorDevice], AnyError>]
        var calls = 0
        var isWaiting = false
        var sawCancellation = false
    }

    private let record: SpyRecord<State>
    private let onCall: @Sendable () -> Void

    init(_ results: [Result<[SimulatorDevice], AnyError>], onCall: @escaping @Sendable () -> Void = {}) {
        record = SpyRecord(State(results: results))
        self.onCall = onCall
    }

    var calls: Int { record.value.calls }
    var sawCancellation: Bool { record.value.sawCancellation }

    /// Waits until every scripted result has been given and the list is waiting for more.
    func waitUntilWaiting(file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.isWaiting }, "the list to wait", file: file, line: line)
    }

    func waitUntilCancelled(file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.sawCancellation }, "the list to be cancelled", file: file, line: line)
    }

    /// A wait between polls that ends the poll once every scripted result has been given, so the subscribers' streams
    /// finish with everything it emitted.
    var endingAfterTheScript: SimulatorMonitor.Wait {
        { [record] in
            if record.value.results.isEmpty { throw CancellationError() }
        }
    }

    func list() async throws -> [SimulatorDevice] {
        let next = record.update { state in
            state.calls += 1
            return state.results.isEmpty ? nil : state.results.removeFirst()
        }
        onCall()
        if let next {
            return try next.get()
        }
        record.update { $0.isWaiting = true }
        await withTaskCancellationHandler {
            await suspendUntilCancelled()
        } onCancel: { [record] in
            record.update { $0.sawCancellation = true }
        }
        throw CancellationError()
    }
}

/// Gives `first`, then holds the second call until opened, cancelled or not, and gives `held`; the third call gives
/// `then`, and later ones wait until cancelled. Counts the waits between polls.
private final class GatedList: Sendable {
    private struct State {
        var calls = 0
        var waits = 0
        var isHeld = false
        var gate: CheckedContinuation<Void, Never>?
        var isOpen = false
    }

    private let first: [SimulatorDevice]
    private let held: [SimulatorDevice]
    private let then: [SimulatorDevice]
    private let record = SpyRecord(State())

    init(first: [SimulatorDevice], held: [SimulatorDevice], then: [SimulatorDevice]) {
        self.first = first
        self.held = held
        self.then = then
    }

    func waitUntilHeld(file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.isHeld }, "the second list held", file: file, line: line)
    }

    func waitUntilListed(_ calls: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.calls >= calls }, "\(calls) lists", file: file, line: line)
    }

    func waitUntilWaited(_ waits: Int, file: StaticString = #filePath, line: UInt = #line) async {
        await record.wait(until: { $0.waits >= waits }, "\(waits) waits", file: file, line: line)
    }

    func open() {
        let gate = record.update { state in
            state.isOpen = true
            defer { state.gate = nil }
            return state.gate
        }
        gate?.resume()
    }

    var wait: SimulatorMonitor.Wait {
        { [record] in record.update { $0.waits += 1 } }
    }

    func list() async throws -> [SimulatorDevice] {
        let call = record.update {
            $0.calls += 1
            return $0.calls
        }
        switch call {
        case 1:
            return first
        case 2:
            await withCheckedContinuation { continuation in
                let isOpen = record.update { state in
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
            await suspendUntilCancelled()
            throw CancellationError()
        }
    }
}

private func describe(_ result: Result<[SimulatorDevice], any Error>) -> String {
    switch result {
    case .success(let devices): devices.map { "\($0.udid)|\($0.state)" }.joined(separator: " ")
    case .failure: "failure"
    }
}

/// Everything the stream emits until it finishes.
private func emissions(_ stream: AsyncStream<Result<[SimulatorDevice], any Error>>) async -> [String] {
    await allElements(of: stream).map(describe)
}
