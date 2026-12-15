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
        let udid = "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A"
        let launched = Mutex<[String]>([])
        var relaunched: [String] = []
        let relaunching = ProbeRelaunching(
            probeServerIsOn: true, probeIsBundled: true,
            launch: { bundleID, udid, captureText in
                launched.withLock { $0.append("\(bundleID) \(udid) \(captureText)") }
                return 4242
            },
            relaunched: { relaunched.append("\($0) \($1)") })
        let (sut, _, _, _, _) = makeSUT(relaunching: relaunching)
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        sut.watchSimulators(updates)
        monitor.yield([makeDevice(udid: udid, state: "Booted")])
        await assertEventually { !sut.popoverState.simulators.isEmpty }
        var changes = 0
        sut.onChange = { changes += 1 }
        let app = ProcessID(udid: udid, pid: 42)

        let task = sut.relaunches.relaunch(app, bundleID: "com.example.App")

        XCTAssertNotNil(task, "Expected the app relaunched")
        XCTAssertTrue(sut.popoverState.relaunches.probeServerIsOn)
        XCTAssertTrue(sut.popoverState.relaunches.probeIsBundled)
        XCTAssertEqual(sut.popoverState.relaunches.states.keys.map(\.self), [app])
        XCTAssertEqual(changes, 1)

        await task?.value

        XCTAssertTrue(sut.popoverState.relaunches.states.isEmpty)
        XCTAssertEqual(launched.withLock { $0 }, ["com.example.App \(udid) false"])
        XCTAssertEqual(relaunched, ["com.example.App 4242"])
        XCTAssertEqual(changes, 2)
    }

    func test_relaunches_launchWithTheCaptureSettingAsItIsThen() async {
        let udid = "3AC75E3C-D6ED-4E8E-B42E-09A1A9D63B0A"
        let launched = Mutex<[Bool]>([])
        let relaunching = ProbeRelaunching(
            probeServerIsOn: true, probeIsBundled: true,
            launch: { _, _, captureText in
                launched.withLock { $0.append(captureText) }
                return 4242
            },
            relaunched: { _, _ in })
        let (sut, _, _, _, _) = makeSUT(relaunching: relaunching)
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        sut.watchSimulators(updates)
        monitor.yield([makeDevice(udid: udid, state: "Booted")])
        await assertEventually { !sut.popoverState.simulators.isEmpty }

        await sut.relaunches.relaunch(ProcessID(udid: udid, pid: 42), bundleID: "com.example.App")?.value
        sut.updateSettings { $0.setCaptureText(true) }
        await sut.relaunches.relaunch(ProcessID(udid: udid, pid: 42), bundleID: "com.example.App")?.value

        XCTAssertEqual(launched.withLock { $0 }, [false, true])
    }
}
