import BrimCore
import Foundation
import Synchronization
import XCTest

@MainActor
final class SimulatorListTests: XCTestCase {
    func test_watch_keepsTheLatestList() async {
        let sut = makeSUT()
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let first = [makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Shutdown")]
        let second = [makeDevice(udid: "A", state: "Shutdown")]

        sut.watch(updates)
        monitor.yield(.success(first))
        await assertEventually { sut.devices == first }
        monitor.yield(.success(second))

        await assertEventually { sut.devices == second }
    }

    func test_watch_keepsTheLastListAfterAFailedPoll() async throws {
        let sut = makeSUT()
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let devices = [makeDevice(udid: "A", state: "Booted")]

        sut.watch(updates)
        monitor.yield(.success(devices))
        await assertEventually { sut.devices == devices }
        monitor.yield(.failure(anyError()))

        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(sut.devices, devices)
    }

    func test_watch_stopsReadingWhenTheListGoes() async {
        var sut: SimulatorList? = makeSUT()
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let terminated = Mutex(false)
        monitor.onTermination = { _ in terminated.withLock { $0 = true } }

        sut?.watch(updates)
        sut = nil

        await assertEventually { terminated.withLock { $0 } }
    }

    func test_watch_readsOnlyTheLatestUpdatesAndTellsOfEachList() async throws {
        var changes = 0
        let sut = makeSUT { changes += 1 }
        let (old, oldMonitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let (new, newMonitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let devices = [makeDevice(udid: "A", state: "Booted")]

        sut.watch(old)
        sut.watch(new)
        oldMonitor.yield(.success([makeDevice(udid: "B", state: "Booted")]))
        newMonitor.yield(.success(devices))

        await assertEventually { sut.devices == devices }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(sut.devices, devices)
        XCTAssertEqual(changes, 1)
    }

    // MARK: - Helpers

    private func makeSUT(changed: @escaping @MainActor () -> Void = {}, file: StaticString = #filePath, line: UInt = #line) -> SimulatorList {
        let sut = SimulatorList(changed: changed)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
