import BrimProbeCore
import Synchronization
import XCTest

@MainActor
final class ProbeClientRetryingTests: XCTestCase {
    func test_defaultBackoff_doublesFromAQuarterSecondUpToFiveSeconds() {
        let delays = (1...8).map(ProbeClient.defaultBackoff)

        XCTAssertEqual(delays, [250, 500, 1_000, 2_000, 4_000, 5_000, 5_000, 5_000].map(Duration.milliseconds))
    }

    func test_send_withNobodyListeningRetriesCountingTheAttemptsUp() throws {
        let attempts = Mutex<[Int]>([])
        let sut = makeSUT(path: try makeSocketPath(), backoff: { attempt in
            attempts.withLock { $0.append(attempt) }
            return .milliseconds(10)
        })

        sut.send(makeEvent(1))

        XCTAssertTrue(eventually { attempts.withLock { $0.count } >= 3 })
        XCTAssertEqual(attempts.withLock { Array($0.prefix(3)) }, [1, 2, 3])
    }

    func test_send_deliversWhatsQueuedOnceBrimListens() throws {
        let path = try makeSocketPath()
        let sut = makeSUT(path: path)
        let events = (1...3).map(makeEvent)
        events.forEach(sut.send)
        XCTAssertEqual(sut.statistics().queued, 3)

        let listener = try TestListener(path: path)

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(3), events.map(line(of:)))
    }

    func test_send_whileARetryIsPendingWaitsForIt() throws {
        let path = try makeSocketPath()
        let sut = makeSUT(path: path, backoff: { _ in .milliseconds(500) })
        sut.send(makeEvent(1))
        XCTAssertEqual(sut.statistics().queued, 1)
        let listener = try TestListener(path: path)

        sut.send(makeEvent(2))

        XCTAssertNil(listener.accept(timeout: .milliseconds(150)), "Expected the send to wait for the pending retry")
        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(2), [line(of: makeEvent(1)), line(of: makeEvent(2))])
    }

    func test_connecting_afterDropsSendsAReportOfThemFirst() throws {
        let path = try makeSocketPath()
        let reported = Mutex<[Int]>([])
        let sut = makeSUT(path: path, capacity: 2, statusReport: { dropped in
            reported.withLock { $0.append(dropped) }
            return makeReport(dropped: dropped)
        })
        (1...5).map(makeEvent).forEach(sut.send)
        XCTAssertEqual(sut.statistics().droppedSinceReport, 3)

        let listener = try TestListener(path: path)

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(3), [line(of: makeReport(dropped: 3)), line(of: makeEvent(4)), line(of: makeEvent(5))])
        XCTAssertEqual(reported.withLock { $0 }, [3])
        XCTAssertEqual(sut.statistics(), .init(isConnected: true, queued: 0, sent: 2, droppedSinceReport: 0))
    }

    func test_send_refusesALineLongerThanBrimTakesAndCountsItAsDropped() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path)

        sut.send(makeEvent(1, lineLength: ProbeClient.maxLineLength + 1))
        sut.send(makeEvent(2))

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(2), [line(of: makeReport(dropped: 1)), line(of: makeEvent(2))])
        XCTAssertEqual(sut.statistics(), .init(isConnected: true, queued: 0, sent: 1, droppedSinceReport: 0))
    }

    func test_send_writesALineAsLongAsBrimTakes() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path)
        let event = makeEvent(1, lineLength: ProbeClient.maxLineLength)

        sut.send(event)

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(1, timeout: .seconds(5)), [line(of: event)])
    }

    func test_send_whileConnectedReportsARefusedLineOnceNothingElseIsQueued() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path)
        sut.send(makeEvent(1))
        let connection = try XCTUnwrap(listener.accept())
        XCTAssertEqual(connection.readLines(1), [line(of: makeEvent(1))])

        sut.send(makeEvent(2, lineLength: ProbeClient.maxLineLength + 1))
        XCTAssertEqual(connection.readLines(1), [line(of: makeReport(dropped: 1))])
        sut.send(makeEvent(3))

        XCTAssertEqual(connection.readLines(1), [line(of: makeEvent(3))])
        XCTAssertEqual(sut.statistics().droppedSinceReport, 0)
    }

    func test_send_whileConnectedReportsTheDropsAfterTheQueueDrains() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path, capacity: 10)
        let events = (1...300).map(makeLargeEvent)
        events.forEach(sut.send)
        XCTAssertGreaterThan(sut.statistics().droppedSinceReport, 0, "Expected the buffer to drop")

        let lines = try XCTUnwrap(listener.accept()).readLines(301, timeout: .seconds(1))

        let delivered = lines.count - 1
        XCTAssertEqual(lines.last, line(of: makeReport(dropped: 300 - delivered)))
        XCTAssertEqual(Array(lines.dropLast()), events.map(line(of:)).filter(lines.contains), "Expected the events before the report, in order")
        XCTAssertEqual(sut.statistics().droppedSinceReport, 0)
    }

    // MARK: - Helpers

    private func makeSUT(
        path: String, capacity: Int = ProbeClient.defaultCapacity, backoff: @escaping ProbeClient.Backoff = { _ in .milliseconds(10) },
        statusReport: @escaping ProbeClient.StatusReport = { makeReport(dropped: $0) }, file: StaticString = #filePath, line: UInt = #line
    ) -> ProbeClient {
        let sut = ProbeClient(path: path, capacity: capacity, backoff: backoff, statusReport: statusReport)
        trackForMemoryLeaks(sut, file: file, line: line)
        addTeardownBlock { [weak sut] in sut?.close() }
        return sut
    }
}
