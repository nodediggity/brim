// swift-format-ignore-file: AlwaysUseLowerCamelCase

import BrimCore
import Synchronization
import XCTest

extension TrackingTests {
    func test_popoverState_offersNoRelaunchWithoutTheProbe() {
        let (sut, _, _, _, _) = makeSUT()

        XCTAssertFalse(sut.popoverState.relaunches.probeServerIsOn)
        XCTAssertFalse(sut.popoverState.relaunches.probeIsBundled)
    }

    func test_relaunches_relaunchAnAppOnAWatchedSimulatorShowingItInThePopover() async {
        let launched = Mutex<[String]>([])
        var relaunched: [String] = []
        let (answer, answering) = AsyncStream<Void>.makeStream()
        let relaunching = ProbeRelaunchConfiguration(
            probeServerIsOn: true, probeIsBundled: true,
            launch: { bundleID, udid, captureText in
                launched.withLock { $0.append("\(bundleID) \(udid) \(captureText)") }
                for await _ in answer { break }
                return 4242
            },
            relaunched: { relaunched.append("\($0) \($1)") })
        let sut = await makeSUTWatchingABootedSimulator(relaunching: relaunching)
        var changes = 0
        sut.onChange = { changes += 1 }
        let app = ProcessID(udid: bootedUDID, pid: 42)

        let task = sut.relaunches.relaunch(app, bundleID: "com.example.App")

        XCTAssertNotNil(task, "Expected the app relaunched")
        XCTAssertTrue(sut.popoverState.relaunches.probeServerIsOn)
        XCTAssertTrue(sut.popoverState.relaunches.probeIsBundled)
        XCTAssertEqual(sut.popoverState.relaunches.states.keys.map(\.self), [app])
        XCTAssertEqual(changes, 1)

        answering.yield()
        await task?.value

        XCTAssertTrue(sut.popoverState.relaunches.states.isEmpty)
        XCTAssertEqual(launched.withLock { $0 }, ["com.example.App \(bootedUDID) false"])
        XCTAssertEqual(relaunched, ["com.example.App 4242"])
        XCTAssertEqual(changes, 2)
    }

    func test_relaunches_launchWithTheCaptureSettingAsItIsThen() async {
        let launched = Mutex<[Bool]>([])
        let relaunching = ProbeRelaunchConfiguration(
            probeServerIsOn: true, probeIsBundled: true,
            launch: { _, _, captureText in
                launched.withLock { $0.append(captureText) }
                return 4242
            },
            relaunched: { _, _ in })
        let sut = await makeSUTWatchingABootedSimulator(relaunching: relaunching)

        await sut.relaunches.relaunch(ProcessID(udid: bootedUDID, pid: 42), bundleID: "com.example.App")?.value
        sut.updateSettings { $0.setCaptureText(true) }
        await sut.relaunches.relaunch(ProcessID(udid: bootedUDID, pid: 42), bundleID: "com.example.App")?.value

        XCTAssertEqual(launched.withLock { $0 }, [false, true])
    }

    // MARK: - Helpers

    private var bootedUDID: String { "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A" }

    private func makeSUTWatchingABootedSimulator(
        relaunching: ProbeRelaunchConfiguration, file: StaticString = #filePath, line: UInt = #line
    ) async -> Tracking {
        let (sut, _, _, _, _) = makeSUT(relaunching: relaunching, file: file, line: line)
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        let watching = sut.watchSimulators(updates)
        monitor.yield([makeDevice(udid: bootedUDID, state: "Booted")])
        monitor.finish()
        await watching.value
        XCTAssertFalse(sut.popoverState.simulators.isEmpty, "Expected the booted simulator listed", file: file, line: line)
        return sut
    }
}
