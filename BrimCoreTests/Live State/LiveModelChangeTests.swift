import BrimCore
import Foundation
import XCTest

@MainActor
final class LiveModelChangeTests: XCTestCase {
    func test_eachChangeTellsTheModelsObserver() {
        let sut = makeSUT()
        let key = Session.Key(processID: ProcessID(pid: 4242), session: "s1")
        let changes: [(String, (LiveModel) -> Void)] = [
            ("start", { $0.start() }),
            ("apply", { $0.apply(makeEvent(makeSessionStarted("s1"), timestamp: self.nowMs)) }),
            ("tick", { $0.tick() }),
            ("setPaused", { $0.setPaused(true) }),
            ("select", { $0.select(key) }),
            ("showEndedSessions", { $0.showEndedSessions() }),
            ("goBack", { $0.goBack() }),
            ("startDemo", { $0.startDemo() }),
            ("stopDemo", { $0.stopDemo() }),
        ]
        var changed = 0
        sut.onChange = { changed += 1 }

        for (name, change) in changes {
            let before = changed
            change(sut)
            XCTAssertGreaterThan(changed, before, "Expected \(name) to tell the observer")
        }
    }

    func test_aSourcesEventTellsTheObserverOnceItsLatencyIsCounted() async {
        let sut = makeSUT()
        let source = EventSourceSpy(kind: .log)
        var latencyCounts: [Int] = []
        sut.onChange = { [weak sut] in latencyCounts.append(sut?.latency.count ?? -1) }

        sut.consume(source)
        source.send(makeEvent(makeSessionStarted("s1"), source: .log, timestamp: nowMs))

        await assertEventually { latencyCounts == [1] }
    }

    func test_aSourcesHealthTellsTheObserver() async {
        let sut = makeSUT()
        let source = EventSourceSpy(kind: .log)
        var changed = 0
        sut.onChange = { changed += 1 }

        sut.consume(source)
        source.send(.running)

        await assertEventually { changed == 1 }
    }

    func test_aSimulatorsUpdateTellsTheObserver() async {
        let sut = makeSUT()
        let (updates, monitor) = AsyncStream<SimulatorMonitor.Update>.makeStream()
        var simulatorCounts: [Int] = []
        sut.onChange = { [weak sut] in simulatorCounts.append(sut?.simulators.count ?? -1) }

        sut.watchSimulators(updates)
        monitor.yield(.success([makeDevice(state: "Booted")]))

        await assertEventually { simulatorCounts == [1] }
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> LiveModel {
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let sut = LiveModel(menuBar: MenuBarGlyphViewSpy(), now: { time.now() }, makeDemo: { EventSourceSpy(kind: .demo) })
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }
}
