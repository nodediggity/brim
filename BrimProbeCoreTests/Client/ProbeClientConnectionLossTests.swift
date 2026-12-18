import BrimProbeCore
import Synchronization
import XCTest

@MainActor
final class ProbeClientConnectionLossTests: XCTestCase {
    func test_send_onAFullConnectionKeepsWhatsQueuedAndResumesOnceBrimReads() throws {
        let (sut, brim, _) = makeClient()
        brim.listen(room: 3_000)
        let events = (1...3).map(makeLargeEvent)
        events.forEach(sut.send)
        XCTAssertEqual(sut.statistics().queued, 2, "Expected the connection to fill")

        try XCTUnwrap(brim.connections.first).read()

        XCTAssertEqual(brim.connections.first?.lines, events.map(line(of:)))
        XCTAssertEqual(sut.statistics().sent, 3)
    }

    func test_deinit_whileWaitingForRoomLetsTheClientGoAndCloses() throws {
        let brim = BrimSpy(queue: queue)
        var sut: ProbeClient? = ProbeClient(
            path: "/tmp/probe.sock", statusReport: { makeReport(dropped: $0) }, queue: queue, connect: { brim.connect(to: $0, on: $1) },
            scheduleRetry: { _, _, _ in })
        weak let released = sut
        brim.listen(room: 0)
        sut?.send(makeEvent(1))
        let connection = try XCTUnwrap(brim.connections.first)

        sut = nil

        XCTAssertNil(released, "Expected nothing to hold the client")
        XCTAssertTrue(connection.isClosed, "Expected the client to close its end")
    }

    func test_send_resendsALineCutOffWholeAfterBrimCloses() throws {
        let (sut, brim, retries) = makeClient()
        brim.listen(room: 1_000)
        let events = [makeEvent(1, lineLength: 600_000), makeEvent(2)]
        events.forEach(sut.send)
        let first = try XCTUnwrap(brim.connections.first)
        XCTAssertEqual(first.received.count, 1_000)

        brim.listen()
        first.closeByBrim()
        retries.fire()

        XCTAssertEqual(brim.connections.last?.lines, [line(of: makeReport(dropped: 0))] + events.map(line(of:)))
        XCTAssertEqual(sut.statistics().sent, 2, "Expected every line written whole once")
    }

    func test_send_buildsAReportCutOffByBrimClosingAgain() throws {
        let reported = Mutex<[Int]>([])
        let (sut, brim, retries) = makeClient(
            capacity: 2,
            statusReport: { dropped in
                reported.withLock { $0.append(dropped) }
                return makeLargeReport(dropped: dropped)
            })
        (1...5).map(makeEvent).forEach(sut.send)
        XCTAssertEqual(sut.statistics().droppedSinceReport, 3)
        brim.listen(room: 1_000)
        retries.fire()
        let first = try XCTUnwrap(brim.connections.first)

        brim.listen()
        first.closeByBrim()
        retries.fire()

        XCTAssertEqual(brim.connections.last?.lines, [line(of: makeLargeReport(dropped: 3)), line(of: makeEvent(4)), line(of: makeEvent(5))])
        XCTAssertEqual(reported.withLock { $0 }, [3, 3])
    }

    func test_send_countsTheAttemptsAgainAfterACompleteWrite() throws {
        let attempts = Mutex<[Int]>([])
        let (sut, brim, retries) = makeClient(backoff: { attempt in
            attempts.withLock { $0.append(attempt) }
            return .milliseconds(10)
        })
        sut.send(makeEvent(1))
        retries.fire()
        brim.listen()
        retries.fire()
        let connection = try XCTUnwrap(brim.connections.first)
        XCTAssertEqual(connection.lines, [line(of: makeEvent(1))])

        connection.closeByBrim()
        sut.send(makeEvent(2))

        XCTAssertEqual(retries.delays.count, 3)
        XCTAssertEqual(attempts.withLock { $0 }, [1, 2, 1])
    }

    func test_send_keepsCountingTheAttemptsWhileBrimClosesBeforeALineIsWhole() throws {
        let attempts = Mutex<[Int]>([])
        let (sut, brim, retries) = makeClient(
            capacity: 1,
            backoff: { attempt in
                attempts.withLock { $0.append(attempt) }
                return .milliseconds(10)
            }, statusReport: { makeLargeReport(dropped: $0) })
        (1...2).map(makeEvent).forEach(sut.send)
        XCTAssertEqual(sut.statistics().droppedSinceReport, 1)
        brim.listen(room: 1_000)

        for _ in 1...2 {
            retries.fire()
            try XCTUnwrap(brim.connections.last).closeByBrim()
        }

        XCTAssertEqual(brim.connections.count, 2)
        XCTAssertEqual(attempts.withLock { $0 }, [1, 2, 3])
    }

    func test_send_keepsCountingTheAttemptsWhileBrimClosesBeforeAnEventIsWhole() throws {
        let attempts = Mutex<[Int]>([])
        let (sut, brim, retries) = makeClient(backoff: { attempt in
            attempts.withLock { $0.append(attempt) }
            return .milliseconds(10)
        })
        brim.listen()
        sut.send(makeEvent(1))
        try XCTUnwrap(brim.connections.first).closeByBrim()
        brim.listen(room: line(of: makeReport(dropped: 0)).count + 1_000)

        sut.send(makeEvent(2, lineLength: 600_000))
        for _ in 1...2 {
            retries.fire()
            let connection = try XCTUnwrap(brim.connections.last)
            XCTAssertEqual(connection.lines, [line(of: makeReport(dropped: 0))])
            connection.closeByBrim()
        }

        XCTAssertEqual(attempts.withLock { $0 }, [1, 2, 3])
    }

    // MARK: - Helpers

    private let queue = DispatchQueue(label: "ProbeClientConnectionLossTests")
}
