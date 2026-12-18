import BrimProbeCore
import Synchronization
import XCTest

@MainActor
final class ProbeClientRetryingTests: XCTestCase {
    func test_defaultBackoff_doublesFromAQuarterSecondUpToFiveSeconds() {
        let delays = (1...8).map(ProbeClient.defaultBackoff)

        XCTAssertEqual(delays, [250, 500, 1_000, 2_000, 4_000, 5_000, 5_000, 5_000].map(Duration.milliseconds))
    }

    func test_send_withNobodyListeningRetriesAfterTheBackoffCountingTheAttemptsUp() {
        let attempts = Mutex<[Int]>([])
        let (sut, brim, retries) = makeClient(backoff: { attempt in
            attempts.withLock { $0.append(attempt) }
            return .milliseconds(attempt * 100)
        })

        sut.send(makeEvent(1))
        retries.fire()
        retries.fire()

        XCTAssertEqual(brim.connectAttempts, 3)
        XCTAssertEqual(retries.delays, [100, 200, 300].map(Duration.milliseconds))
        XCTAssertEqual(attempts.withLock { $0 }, [1, 2, 3])
    }

    func test_send_deliversWhatsQueuedOnceBrimListens() {
        let (sut, brim, retries) = makeClient()
        let events = (1...3).map(makeEvent)
        events.forEach(sut.send)
        XCTAssertEqual(sut.statistics().queued, 3)

        brim.listen()
        retries.fire()

        XCTAssertEqual(brim.connections.first?.lines, events.map(line(of:)))
    }

    func test_send_whileARetryIsPendingWaitsForIt() {
        let (sut, brim, retries) = makeClient()
        sut.send(makeEvent(1))
        brim.listen()

        sut.send(makeEvent(2))

        XCTAssertEqual(brim.connectAttempts, 1, "Expected the send to wait for the pending retry")
        retries.fire()
        XCTAssertEqual(brim.connections.first?.lines, [line(of: makeEvent(1)), line(of: makeEvent(2))])
    }

    func test_connecting_afterDropsSendsAReportOfThemFirst() {
        let reported = Mutex<[Int]>([])
        let (sut, brim, retries) = makeClient(
            capacity: 2,
            statusReport: { dropped in
                reported.withLock { $0.append(dropped) }
                return makeReport(dropped: dropped)
            })
        (1...5).map(makeEvent).forEach(sut.send)
        XCTAssertEqual(sut.statistics().droppedSinceReport, 3)

        brim.listen()
        retries.fire()

        XCTAssertEqual(brim.connections.first?.lines, [line(of: makeReport(dropped: 3)), line(of: makeEvent(4)), line(of: makeEvent(5))])
        XCTAssertEqual(reported.withLock { $0 }, [3])
        XCTAssertEqual(sut.statistics(), .init(isConnected: true, queued: 0, sent: 2, droppedSinceReport: 0))
    }

    func test_send_refusesALineLongerThanBrimTakesAndCountsItAsDropped() {
        let (sut, brim, _) = makeClient()
        brim.listen()

        sut.send(makeEvent(1, lineLength: ProbeClient.maxLineLength + 1))
        sut.send(makeEvent(2))

        XCTAssertEqual(brim.connections.first?.lines, [line(of: makeReport(dropped: 1)), line(of: makeEvent(2))])
        XCTAssertEqual(sut.statistics(), .init(isConnected: true, queued: 0, sent: 1, droppedSinceReport: 0))
    }

    func test_send_writesALineAsLongAsBrimTakes() {
        let (sut, brim, _) = makeClient()
        brim.listen()
        let event = makeEvent(1, lineLength: ProbeClient.maxLineLength)

        sut.send(event)

        XCTAssertEqual(brim.connections.first?.lines, [line(of: event)])
    }

    func test_send_whileConnectedReportsARefusedLineOnceNothingElseIsQueued() throws {
        let (sut, brim, _) = makeClient()
        brim.listen()
        sut.send(makeEvent(1))
        let connection = try XCTUnwrap(brim.connections.first)

        sut.send(makeEvent(2, lineLength: ProbeClient.maxLineLength + 1))
        sut.send(makeEvent(3))

        XCTAssertEqual(connection.lines, [line(of: makeEvent(1)), line(of: makeReport(dropped: 1)), line(of: makeEvent(3))])
        XCTAssertEqual(sut.statistics().droppedSinceReport, 0)
    }

    func test_send_whileConnectedReportsTheDropsAfterTheQueueDrains() throws {
        let (sut, brim, _) = makeClient(capacity: 10)
        brim.listen(room: 0)
        let events = (1...300).map(makeEvent)
        events.forEach(sut.send)
        XCTAssertEqual(sut.statistics().droppedSinceReport, 289)

        try XCTUnwrap(brim.connections.first).read()

        XCTAssertEqual(
            brim.connections.first?.lines, ([events[0]] + events.suffix(10)).map(line(of:)) + [line(of: makeReport(dropped: 289))],
            "Expected the line in flight, then the newest events, then the report")
        XCTAssertEqual(sut.statistics().droppedSinceReport, 0)
    }
}
