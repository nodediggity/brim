import BrimCore
import Synchronization
import XCTest

@MainActor
final class ProbeRelaunchesTests: XCTestCase {
    func test_init_hasNoRelaunches() {
        let (sut, launches, _) = makeSUT()

        XCTAssertNil(state(of: app, in: sut))
        XCTAssertEqual(launches.calls, [])
    }

    func test_relaunch_launchesTheAppWithTheCurrentCaptureSettingAndIsRunning() async {
        let captureText = Box(false)
        let (sut, launches, changes) = makeSUT(captureText: { captureText.value })

        captureText.value = true
        sut.relaunch(app, bundleID: "com.example.App")

        XCTAssertEqual(state(of: app, in: sut), .running)
        await launches.waitUntilCalled(1)
        XCTAssertEqual(launches.calls, [Launch(bundleID: "com.example.App", udid: bootedUDID, captureText: true)])
        XCTAssertEqual(changes.value, 1)
    }

    func test_relaunch_aLaunchThatAnswersAtOnceHasEndedWhenRelaunchReturns() {
        let (sut, _, changes) = makeSUT(launch: { _, _, _ in throw anyError() })

        sut.relaunch(app, bundleID: "com.example.App")

        XCTAssertEqual(state(of: app, in: sut), .failed(anyError()))
        XCTAssertEqual(changes.value, 2)
    }

    func test_relaunch_isClearedAndReportedOnceTheAppIsRelaunched() async {
        let relaunched = Box<[String]>([])
        let (sut, launches, changes) = makeSUT(relaunched: { relaunched.value.append("\($0) \($1)") })

        let task = sut.relaunch(app, bundleID: "com.example.App")
        await launches.complete(0, with: .success(4242))
        await task?.value

        XCTAssertNil(state(of: app, in: sut))
        XCTAssertEqual(relaunched.value, ["com.example.App 4242"])
        XCTAssertEqual(changes.value, 2)
    }

    func test_relaunch_failsWithTheLaunchsErrorUntilDismissed() async {
        let relaunched = Box(0)
        let (sut, launches, changes) = makeSUT(relaunched: { _, _ in relaunched.value += 1 })

        let task = sut.relaunch(app, bundleID: "com.example.App")
        await launches.complete(0, with: .failure(anyError()))
        await task?.value

        XCTAssertEqual(state(of: app, in: sut), .failed(anyError()))
        XCTAssertEqual(relaunched.value, 0)
        XCTAssertEqual(changes.value, 2)

        sut.dismiss(app)

        XCTAssertNil(state(of: app, in: sut))
        XCTAssertEqual(changes.value, 3)
    }

    func test_relaunch_isIgnoredWhileTheAppIsRelaunching() async {
        let (sut, launches, changes) = makeSUT()
        sut.relaunch(app, bundleID: "com.example.App")
        await launches.waitUntilCalled(1)

        XCTAssertNil(sut.relaunch(app, bundleID: "com.example.App"))

        XCTAssertEqual(launches.calls.count, 1)
        XCTAssertEqual(changes.value, 1)
    }

    func test_relaunch_isIgnoredWhenTheAppCantBeRelaunched() {
        let (sut, launches, changes) = makeSUT()

        XCTAssertNil(sut.relaunch(ProcessID(udid: nil, pid: 7), bundleID: "com.example.App"))
        XCTAssertNil(sut.relaunch(app, bundleID: nil))

        XCTAssertEqual(launches.calls, [])
        XCTAssertNil(state(of: app, in: sut))
        XCTAssertEqual(changes.value, 0)
    }

    func test_relaunch_runsAgainAfterAFailure() async {
        let (sut, launches, _) = makeSUT()
        let task = sut.relaunch(app, bundleID: "com.example.App")
        await launches.complete(0, with: .failure(anyError()))
        await task?.value

        sut.relaunch(app, bundleID: "com.example.App")

        XCTAssertEqual(state(of: app, in: sut), .running)
        await launches.waitUntilCalled(2)
    }

    func test_relaunch_followsEachAppApart() async {
        let other = ProcessID(udid: bootedUDID, pid: 43)
        let (sut, launches, _) = makeSUT()

        let first = sut.relaunch(app, bundleID: "com.example.App")
        sut.relaunch(other, bundleID: "com.example.Other")
        await launches.waitUntilCalled(2)
        await launches.complete(launches.calls.firstIndex { $0.bundleID == "com.example.App" } ?? -1, with: .failure(anyError()))
        await first?.value

        XCTAssertEqual(state(of: app, in: sut), .failed(anyError()))
        XCTAssertEqual(state(of: other, in: sut), .running)
    }

    func test_dismiss_leavesARelaunchThatIsRunning() {
        let (sut, _, changes) = makeSUT()
        sut.relaunch(app, bundleID: "com.example.App")

        sut.dismiss(app)

        XCTAssertEqual(state(of: app, in: sut), .running)
        XCTAssertEqual(changes.value, 1)
    }

    func test_unavailability_isTheReasonForTheAppFromWhatBrimKnows() {
        let simulators = Box([makeDevice(udid: bootedUDID, state: "Booted")])
        let (sut, _, _) = makeSUT(simulators: { simulators.value })
        XCTAssertNil(sut.unavailability(of: app, bundleID: "com.example.App"))

        simulators.value = [makeDevice(udid: bootedUDID, state: "Shutdown")]

        XCTAssertEqual(sut.unavailability(of: app, bundleID: "com.example.App"), .simulatorNotRunning)
        XCTAssertEqual(makeSUT(probeServerIsOn: false).sut.unavailability(of: app, bundleID: "com.example.App"), .probeServerOff)
        XCTAssertEqual(makeSUT(probeIsBundled: false).sut.unavailability(of: app, bundleID: "com.example.App"), .probeNotBundled)
    }

    func test_relaunches_isWhatThePopoverIsWordedFrom() async {
        let other = ProcessID(udid: bootedUDID, pid: 43)
        let (sut, launches, _) = makeSUT(probeServerIsOn: true, probeIsBundled: false)
        let failed = sut.relaunch(other, bundleID: "com.example.Other")

        XCTAssertNil(failed, "Expected no relaunch without the probe")
        XCTAssertEqual(sut.relaunches.probeServerIsOn, true)
        XCTAssertEqual(sut.relaunches.probeIsBundled, false)
        XCTAssertTrue(sut.relaunches.states.isEmpty)
        XCTAssertEqual(launches.calls, [])
    }

    // MARK: - Helpers

    private let app = ProcessID(udid: bootedUDID, pid: 42)

    private func makeSUT(
        simulators: @escaping @MainActor () -> [SimulatorDevice] = { [makeDevice(udid: bootedUDID, state: "Booted")] },
        probeServerIsOn: Bool = true, probeIsBundled: Bool = true, captureText: @escaping @MainActor () -> Bool = { false },
        relaunched: @escaping @MainActor (String, Int32) -> Void = { _, _ in }, launch: ProbeRelaunches.Launch? = nil,
        file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: ProbeRelaunches, launches: LaunchSpy, changes: Box<Int>) {
        let launches = LaunchSpy()
        let changes = Box(0)
        let configuration = ProbeRelaunchConfiguration(
            probeServerIsOn: probeServerIsOn, probeIsBundled: probeIsBundled,
            launch: launch ?? { try await launches.launch(bundleID: $0, udid: $1, captureText: $2) }, relaunched: relaunched)
        let sut = ProbeRelaunches(configuration, simulators: simulators, captureText: captureText, changed: { changes.value += 1 })
        addTeardownBlock { launches.endWaiting() }
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, launches, changes)
    }

    /// A relaunch's state as a value to compare, a failure by the test's error it carries.
    private enum Observed: Equatable {
        case running
        case failed(AnyError?)
    }

    private func state(of process: ProcessID, in sut: ProbeRelaunches) -> Observed? {
        switch sut.relaunches.states[process] {
        case .running: .running
        case .failed(let error): .failed(error as? AnyError)
        case nil: nil
        }
    }

    private struct Launch: Equatable {
        let bundleID: String
        let udid: String
        let captureText: Bool
    }

    @MainActor
    private final class Box<Value> {
        var value: Value

        init(_ value: Value) {
            self.value = value
        }
    }

    /// Records each launch and keeps it running until the test completes it.
    private final class LaunchSpy: Sendable {
        private let record = SpyRecord<(calls: [Launch], waiting: [CheckedContinuation<Int32, any Error>?])>(([], []))

        var calls: [Launch] {
            record.value.calls
        }

        func launch(bundleID: String, udid: String, captureText: Bool) async throws -> Int32 {
            try await withCheckedThrowingContinuation { continuation in
                record.update {
                    $0.calls.append(Launch(bundleID: bundleID, udid: udid, captureText: captureText))
                    $0.waiting.append(continuation)
                }
            }
        }

        func waitUntilCalled(_ count: Int, file: StaticString = #filePath, line: UInt = #line) async {
            await record.wait(until: { $0.calls.count >= count }, "\(count) launches", file: file, line: line)
        }

        /// Ends every launch still waiting, so none is left behind.
        func endWaiting() {
            let waiting = record.update { state in state.waiting.indices.compactMap { state.waiting[$0].take() } }
            for continuation in waiting { continuation.resume(throwing: CancellationError()) }
        }

        /// Completes the launch at `index` in `calls`, once it has been made.
        func complete(_ index: Int, with result: Result<Int32, AnyError>, file: StaticString = #filePath, line: UInt = #line) async {
            await waitUntilCalled(index + 1, file: file, line: line)
            guard index >= 0, let continuation = record.update({ index < $0.waiting.count ? $0.waiting[index].take() : nil }) else {
                return XCTFail("No launch \(index) waiting", file: file, line: line)
            }
            continuation.resume(with: result.mapError { $0 })
        }
    }
}

private let bootedUDID = "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A"
