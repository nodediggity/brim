import BrimProbeCore
import Synchronization
import XCTest

@MainActor
final class ProbeClientConnectionStateTests: XCTestCase {
    func test_send_withNobodyListeningTellsOnceOfTheFailedConnect() {
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let (sut, brim, retries) = makeClient(stateHandler: { change in changes.withLock { $0.append(change) } })

        sut.send(makeEvent(1))
        retries.fire()
        retries.fire()

        XCTAssertEqual(brim.connectAttempts, 3)
        XCTAssertEqual(changes.withLock { $0 }, [.disconnected(reason: "connect: No such file or directory (errno 2)")])
    }

    func test_send_tellsOnceOfTheConnection() {
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let (sut, brim, _) = makeClient(stateHandler: { change in changes.withLock { $0.append(change) } })
        brim.listen()

        (1...3).map(makeEvent).forEach(sut.send)

        XCTAssertEqual(brim.connections.first?.lines.count, 3)
        XCTAssertEqual(changes.withLock { $0 }, [.connected(dropped: 0)])
    }

    func test_connecting_afterDropsTellsOfThem() {
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let (sut, brim, retries) = makeClient(capacity: 2, stateHandler: { change in changes.withLock { $0.append(change) } })
        (1...5).map(makeEvent).forEach(sut.send)
        XCTAssertEqual(sut.statistics().droppedSinceReport, 3)

        brim.listen()
        retries.fire()

        XCTAssertEqual(brim.connections.first?.lines.count, 3)
        XCTAssertEqual(changes.withLock { $0.last }, .connected(dropped: 3))
    }

    func test_send_afterBrimClosesTellsOfTheFailedWriteThenOfTheNewConnection() throws {
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let (sut, brim, retries) = makeClient(stateHandler: { change in changes.withLock { $0.append(change) } })
        brim.listen()
        sut.send(makeEvent(1))
        try XCTUnwrap(brim.connections.first).closeByBrim()

        sut.send(makeEvent(2))
        retries.fire()

        XCTAssertEqual(brim.connections.last?.lines, [line(of: makeReport(dropped: 0)), line(of: makeEvent(2))])
        XCTAssertEqual(
            changes.withLock { $0 },
            [
                .connected(dropped: 0),
                .disconnected(reason: "write: Broken pipe (errno 32)"),
                .connected(dropped: 0),
            ])
    }
}
