import BrimCore
import Foundation
import XCTest

@MainActor
final class SimulatorListTests: XCTestCase {
    func test_watch_keepsTheLatestList() async {
        let (sut, changes) = makeSUT()
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        let first = [makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Shutdown")]
        let second = [makeDevice(udid: "A", state: "Shutdown")]

        sut.watch(updates)
        monitor.yield(first)
        await changes.wait(until: { $0 == 1 })
        XCTAssertEqual(sut.devices, first)
        monitor.yield(second)

        await changes.wait(until: { $0 == 2 })
        XCTAssertEqual(sut.devices, second)
    }

    func test_watch_endsWhenTheUpdatesFinish() async {
        let (sut, _) = makeSUT()
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        let devices = [makeDevice(udid: "A", state: "Booted")]

        let watching = sut.watch(updates)
        monitor.yield(devices)
        monitor.finish()
        await watching.value

        XCTAssertEqual(sut.devices, devices)
    }

    func test_watch_stopsReadingWhenTheListGoes() async {
        var (sut, _): (SimulatorList?, SpyRecord<Int>) = makeSUT()
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        let terminated = SpyRecord(false)
        monitor.onTermination = { _ in terminated.update { $0 = true } }
        let watching = sut?.watch(updates)

        sut = nil

        await watching?.value
        XCTAssertTrue(terminated.value)
    }

    func test_watch_readsOnlyTheLatestUpdatesAndTellsOfEachList() async {
        let (sut, changes) = makeSUT()
        let (old, oldMonitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        let (new, newMonitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        let devices = [makeDevice(udid: "A", state: "Booted")]

        let watchingOld = sut.watch(old)
        let watchingNew = sut.watch(new)
        oldMonitor.yield([makeDevice(udid: "B", state: "Booted")])
        newMonitor.yield(devices)
        newMonitor.finish()
        await watchingOld.value
        await watchingNew.value

        XCTAssertEqual(sut.devices, devices)
        XCTAssertEqual(changes.value, 1)
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: SimulatorList, changes: SpyRecord<Int>) {
        let changes = SpyRecord(0)
        let sut = SimulatorList { changes.update { $0 += 1 } }
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, changes)
    }
}
