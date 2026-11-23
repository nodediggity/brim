import XCTest
import BrimCore

@MainActor
final class DemoSourceHealthTests: XCTestCase {
    func test_init_isAnIdleDemoSource() async throws {
        let sut = try makeSUT([started("a", at: 0)])

        XCTAssertEqual(sut.kind, .demo)
        let health = await sut.health
        XCTAssertEqual(health, .idle)
    }

    func test_start_reportsRunningThenFinishedAfterTheLastEvent() async throws {
        let sut = try makeSUT([started("a", at: 0), started("b", at: 100)])

        await sut.start()

        let updates = await collect(2, from: sut.healthUpdates)
        XCTAssertEqual(updates, [.running, .finished])
        let health = await sut.health
        XCTAssertEqual(health, .finished)
    }

    func test_start_finishesAtOnceWithNoEvents() async throws {
        let sut = try makeSUT([])

        await sut.start()

        let updates = await collect(2, from: sut.healthUpdates)
        XCTAssertEqual(updates, [.running, .finished])
    }

    func test_start_failsWithTheFileNameWhenTheFileCannotBeRead() async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("missing-\(UUID().uuidString).ndjson")
        let sut = makeSUT(url: url)
        let reason = try readError(at: url)

        await sut.start()

        let expected = SourceHealth.failed(.unreadableFile(name: url.lastPathComponent, reason: reason))
        let updates = await collect(2, from: sut.healthUpdates, timeout: .milliseconds(200))
        XCTAssertEqual(updates, [expected])
        let health = await sut.health
        XCTAssertEqual(health, expected)
    }

    func test_start_skipsLinesThatDoNotDecodeAndReportsThemAsDegraded() async throws {
        let lines = try [started("a", at: 0), started("b", at: 100)].map { String(decoding: try EventEncoder.encode($0), as: UTF8.self) }
        let url = try makeReplayFile(Data([lines[0], "not json", lines[1], #"{"v":2}"#].joined(separator: "\n").utf8))
        let sut = makeSUT(url: url)

        await sut.start()

        let replayed = await collect(2, from: sut.events)
        XCTAssertEqual(replayed.compactMap(\.sessionID), ["a", "b"])
        let updates = await collect(2, from: sut.healthUpdates)
        XCTAssertEqual(updates, [.degraded(.undecodableLines(count: 2, firstLine: 2)), .finished])
    }

    func test_stop_reportsIdleAndReplaysNothingMore() async throws {
        let sut = try makeSUT([started("a", at: 0), started("b", at: 60_000)], sleep: sleepIgnoringCancellation)
        await sut.start()
        _ = await collect(1, from: sut.events)

        await sut.stop()

        let updates = await collect(3, from: sut.healthUpdates, timeout: .milliseconds(200))
        XCTAssertEqual(updates, [.running, .idle])
        let replayed = await collect(1, from: sut.events, timeout: .milliseconds(200))
        XCTAssertEqual(replayed, [])
    }

    func test_stop_reportsNothingWhenAlreadyIdle() async throws {
        let sut = try makeSUT([started("a", at: 0)])

        await sut.stop()

        let updates = await collect(1, from: sut.healthUpdates, timeout: .milliseconds(200))
        XCTAssertEqual(updates, [])
    }

    func test_start_whilePlayingPlaysAgainFromTheBeginningWithoutIdle() async throws {
        let sut = try makeSUT([started("a", at: 0), started("b", at: 60_000)], sleep: sleepUntilCancelled)
        await sut.start()
        _ = await collect(1, from: sut.events)

        await sut.start()

        let replayed = await collect(1, from: sut.events)
        XCTAssertEqual(replayed.compactMap(\.sessionID), ["a"])
        let updates = await collect(2, from: sut.healthUpdates)
        XCTAssertEqual(updates, [.running, .running])
    }

    func test_deinit_finishesBothStreams() async throws {
        var sut: DemoSource? = try makeSUT([started("a", at: 0), started("b", at: 60_000)], sleep: sleepUntilCancelled)
        let (events, healthUpdates) = (sut!.events, sut!.healthUpdates)
        await sut?.start()

        sut = nil

        let eventsFinished = await finishes(events)
        let healthFinished = await finishes(healthUpdates)
        XCTAssertTrue(eventsFinished, "events")
        XCTAssertTrue(healthFinished, "health")
    }

    // MARK: - Helpers

    private let sleepUntilCancelled: @Sendable (Duration) async throws -> Void = { _ in try await Task.sleep(for: .seconds(3600)) }

    /// Returns when cancelled instead of throwing, as a clock might.
    private let sleepIgnoringCancellation: @Sendable (Duration) async throws -> Void = { _ in try? await Task.sleep(for: .seconds(3600)) }

    private func makeSUT(_ events: [Event], sleep: (@Sendable (Duration) async throws -> Void)? = nil, file: StaticString = #filePath, line: UInt = #line) throws -> DemoSource {
        makeSUT(url: try makeReplayFile(events), sleep: sleep, file: file, line: line)
    }

    private func makeSUT(url: URL, sleep: (@Sendable (Duration) async throws -> Void)? = nil, file: StaticString = #filePath, line: UInt = #line) -> DemoSource {
        let time = TimeSpy()
        let sut = DemoSource(url: url, speed: 1, now: time.now, sleep: sleep ?? time.sleep)
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func readError(at url: URL) throws -> String {
        do {
            _ = try Data(contentsOf: url)
            throw XCTSkip("\(url.lastPathComponent) exists")
        } catch {
            return error.localizedDescription
        }
    }
}
