import BrimProbeCore
import XCTest

@MainActor
final class ProbeClientSendingTests: XCTestCase {
    func test_send_writesEachEventAsALineInOrderOverOneConnection() {
        let (sut, brim, _) = makeClient()
        brim.listen()
        let events = (1...200).map(makeEvent)

        events.forEach(sut.send)

        XCTAssertEqual(brim.connections.count, 1, "Expected one connection")
        XCTAssertEqual(brim.connections.first?.lines, events.map(line(of:)))
        XCTAssertEqual(sut.statistics(), .init(isConnected: true, queued: 0, sent: 200, droppedSinceReport: 0))
    }

    func test_init_connectsOnlyOnceThereIsSomethingToSend() {
        let (sut, brim, _) = makeClient()
        brim.listen()

        XCTAssertEqual(brim.connectAttempts, 0)

        sut.send(makeEvent(1))
        XCTAssertEqual(brim.connections.first?.lines, [line(of: makeEvent(1))])
    }

    func test_send_withNobodyListeningKeepsOnlyTheNewestAndCountsTheDrops() {
        let (sut, _, _) = makeClient(capacity: 2)

        (1...5).map(makeEvent).forEach(sut.send)

        XCTAssertEqual(sut.statistics(), .init(isConnected: false, queued: 2, sent: 0, droppedSinceReport: 3))
    }

    func test_close_discardsWhatsQueuedAndLaterSends() {
        let (sut, _, _) = makeClient()
        (1...3).map(makeEvent).forEach(sut.send)

        sut.close()
        sut.send(makeEvent(4))

        XCTAssertEqual(sut.statistics(), .init(isConnected: false, queued: 0, sent: 0, droppedSinceReport: 0))
    }

    func test_close_disconnects() throws {
        let (sut, brim, _) = makeClient()
        brim.listen()
        sut.send(makeEvent(1))
        let connection = try XCTUnwrap(brim.connections.first)

        sut.close()

        XCTAssertTrue(connection.isClosed)
        XCTAssertFalse(sut.statistics().isConnected)
    }

    func test_close_whileARetryIsPendingConnectsNoMore() {
        let (sut, brim, retries) = makeClient()
        sut.send(makeEvent(1))
        brim.listen()

        sut.close()
        retries.fire()

        XCTAssertEqual(brim.connectAttempts, 1)
    }
}
