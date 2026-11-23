import XCTest
import BrimCore

final class DemoSourceTests: XCTestCase {
    override func tearDown() {
        for url in files { try? FileManager.default.removeItem(at: url) }
        super.tearDown()
    }

    func test_start_replaysEventsInTimestampOrderWithTiesInFileOrder() async throws {
        let (sut, _) = try makeSUT([started("a", at: 1000), started("b", at: 1200), started("c", at: 1100), started("d", at: 1100)])

        await sut.start()

        let replayed = await collect(4, from: sut.events)
        XCTAssertEqual(replayed.compactMap(\.sessionID), ["a", "c", "d", "b"])
    }

    func test_start_rebasesTimestampsToTheReplayStartWithGapsDividedBySpeed() async throws {
        let (sut, time) = try makeSUT([started("a", at: 1000), started("b", at: 1400), started("c", at: 3000)], speed: 4)
        let start = time.now().timeIntervalSince1970 * 1000

        await sut.start()

        let replayed = await collect(3, from: sut.events)
        XCTAssertEqual(replayed.map(\.timestamp), [start, start + 100, start + 500])
        XCTAssertEqual(time.sleeps, [100, 400])
    }

    func test_start_replaysAtTheRecordedGapsForASpeedOfZeroOrBelow() async throws {
        for speed in [0, -2.0] {
            let (sut, time) = try makeSUT([started("a", at: 1000), started("b", at: 1300)], speed: speed)
            let start = time.now().timeIntervalSince1970 * 1000

            await sut.start()

            let replayed = await collect(2, from: sut.events)
            XCTAssertEqual(replayed.map(\.timestamp), [start, start + 300], "speed \(speed)")
            XCTAssertEqual(sut.speed, 1, "speed \(speed)")
        }
    }

    func test_start_keepsEverythingButTheTimestampAsRecorded() async throws {
        let recorded = makeEvent(
            makeRequestCompleted("4242-1", "4242-1-1", usage: exact(264, 186), timing: Event.RequestTiming(durationMs: 2100, ttftMs: 333)),
            origin: Event.Origin(udid: "SIM-1", pid: 4242, bundleID: "com.example.App", process: "App"),
            source: .log,
            timestamp: 5000)
        let (sut, time) = try makeSUT([recorded], speed: 3)

        await sut.start()

        var expected = recorded
        expected.timestamp = time.now().timeIntervalSince1970 * 1000
        let replayed = await collect(1, from: sut.events)
        XCTAssertEqual(replayed, [expected])
    }

    func test_start_waitsLessAfterWakingLateSoLaterEventsKeepTheirTimes() async throws {
        let (sut, time) = try makeSUT([started("a", at: 0), started("b", at: 100), started("c", at: 200)], speed: 1, oversleep: .milliseconds(30))
        let start = time.now().timeIntervalSince1970 * 1000

        await sut.start()

        let replayed = await collect(3, from: sut.events)
        XCTAssertEqual(replayed.map(\.timestamp), [start, start + 100, start + 200])
        XCTAssertEqual(time.sleeps, [100, 70])
    }

    // MARK: - Helpers

    private var files: [URL] = []

    private func makeSUT(_ events: [Event], speed: Double = 1, oversleep: Duration = .zero, file: StaticString = #filePath, line: UInt = #line) throws -> (sut: DemoSource, time: TimeSpy) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("demo-\(UUID().uuidString).ndjson")
        try EventEncoder.encode(events).write(to: url)
        files.append(url)
        let time = TimeSpy(oversleep: oversleep)
        let sut = DemoSource(url: url, speed: speed, now: time.now, sleep: time.sleep)
        return (sut, time)
    }

    private func started(_ session: SessionID, at timestamp: Double) -> Event {
        makeEvent(makeSessionStarted(session), source: .demo, timestamp: timestamp)
    }
}
