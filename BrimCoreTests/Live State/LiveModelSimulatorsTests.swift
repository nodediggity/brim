import BrimCore
import Foundation
import Synchronization
import XCTest

@MainActor
final class LiveModelSimulatorsTests: XCTestCase {
    func test_watchSimulators_keepsTheLatestList() async {
        let sut = makeSUT()
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let first = [makeDevice(udid: "A", state: "Booted"), makeDevice(udid: "B", state: "Shutdown")]
        let second = [makeDevice(udid: "A", state: "Shutdown")]

        sut.watchSimulators(updates)
        monitor.yield(.success(first))
        await assertEventually { sut.simulators == first }
        monitor.yield(.success(second))

        await assertEventually { sut.simulators == second }
    }

    func test_watchSimulators_keepsTheLastListAfterAFailedPoll() async throws {
        let sut = makeSUT()
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let devices = [makeDevice(udid: "A", state: "Booted")]

        sut.watchSimulators(updates)
        monitor.yield(.success(devices))
        await assertEventually { sut.simulators == devices }
        monitor.yield(.failure(anyError()))

        try await Task.sleep(for: .milliseconds(50))
        XCTAssertEqual(sut.simulators, devices)
    }

    func test_watchSimulators_stopsReadingWhenTheModelGoes() async {
        var sut: LiveModel? = makeSUT()
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        let terminated = Mutex(false)
        monitor.onTermination = { _ in terminated.withLock { $0 = true } }

        sut?.watchSimulators(updates)
        sut = nil

        await assertEventually { terminated.withLock { $0 } }
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> LiveModel {
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy())
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
