import BrimProbeCore
import Synchronization
import XCTest

/// The client on real Unix sockets, which the tests wait on only for what the client writes or closes.
@MainActor
final class ProbeClientSocketTests: XCTestCase {
    func test_send_writesEachEventAsALineInOrderOverASocket() throws {
        let listener = try TestListener(path: makeSocketPath())
        let (sut, _) = makeSocketClient(path: listener.path)
        let events = (1...200).map(makeEvent)

        events.forEach(sut.send)

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(200), events.map(line(of:)))
        XCTAssertEqual(sut.statistics(), .init(isConnected: true, queued: 0, sent: 200, droppedSinceReport: 0))
    }

    func test_send_neverBlocksAgainstAListenerThatNeverAccepts() throws {
        let listener = try TestListener(path: makeSocketPath())
        let (sut, _) = makeSocketClient(path: listener.path, capacity: 4_000)
        let start = ContinuousClock.now

        (1...2_000).map(makeLargeEvent).forEach(sut.send)

        let statistics = sut.statistics()
        XCTAssertLessThan(ContinuousClock.now - start, .seconds(1))
        XCTAssertTrue(statistics.isConnected)
        XCTAssertGreaterThan(statistics.queued, 0, "Expected the socket to fill")
        XCTAssertEqual(statistics.queued + statistics.sent, 2_000, "Expected nothing lost while the socket is full")
    }

    func test_send_onAFullSocketResumesOnceBrimReads() throws {
        let listener = try TestListener(path: makeSocketPath())
        let (sut, _) = makeSocketClient(path: listener.path)
        let events = (1...300).map(makeLargeEvent)
        events.forEach(sut.send)
        XCTAssertGreaterThan(sut.statistics().queued, 0, "Expected the socket to fill")

        let connection = try XCTUnwrap(listener.accept())

        XCTAssertEqual(connection.readLines(300), events.map(line(of:)))
        XCTAssertEqual(sut.statistics().sent, 300)
    }

    func test_deinit_whileWaitingForRoomClosesTheSocket() throws {
        let listener = try TestListener(path: makeSocketPath())
        var sut: ProbeClient? = ProbeClient(path: listener.path, statusReport: { makeReport(dropped: $0) })
        weak let released = sut
        for event in (1...300).map(makeLargeEvent) { sut?.send(event) }
        XCTAssertGreaterThan(sut?.statistics().queued ?? 0, 0, "Expected the socket to fill")
        let connection = try XCTUnwrap(listener.accept())

        sut = nil

        XCTAssertNil(released, "Expected nothing to hold the client")
        XCTAssertTrue(connection.readToTheEnd(), "Expected the client to close its end")
    }

    func test_send_afterBrimClosesTellsOfTheBrokenPipeAndConnectsAgain() throws {
        let listener = try TestListener(path: makeSocketPath())
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let (sut, retries) = makeSocketClient(path: listener.path, stateHandler: { change in changes.withLock { $0.append(change) } })
        sut.send(makeEvent(1))
        let first = try XCTUnwrap(listener.accept())
        XCTAssertEqual(first.readLines(1), [line(of: makeEvent(1))])
        first.close()

        sut.send(makeEvent(2))
        retries.fire()

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(2), [line(of: makeReport(dropped: 0)), line(of: makeEvent(2))])
        XCTAssertEqual(changes.withLock { $0[1] }, .disconnected(reason: "write: Broken pipe (errno 32)"))
    }

    func test_send_withNobodyListeningTellsOfTheFailedConnect() throws {
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let (sut, _) = makeSocketClient(path: try makeSocketPath(), stateHandler: { change in changes.withLock { $0.append(change) } })

        sut.send(makeEvent(1))

        XCTAssertEqual(sut.statistics(), .init(isConnected: false, queued: 1, sent: 0, droppedSinceReport: 0))
        XCTAssertEqual(changes.withLock { $0 }, [.disconnected(reason: "connect: No such file or directory (errno 2)")])
    }

    func test_send_toAPathTooLongForASocketKeepsWhatsQueued() {
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let (sut, _) = makeSocketClient(
            path: "/tmp/" + String(repeating: "a", count: 200), stateHandler: { change in changes.withLock { $0.append(change) } })

        sut.send(makeEvent(1))

        XCTAssertEqual(sut.statistics(), .init(isConnected: false, queued: 1, sent: 0, droppedSinceReport: 0))
        XCTAssertEqual(changes.withLock { $0 }, [.disconnected(reason: "connect: File name too long (errno 63)")])
    }

    func test_close_closesTheSocket() throws {
        let listener = try TestListener(path: makeSocketPath())
        let (sut, _) = makeSocketClient(path: listener.path)
        sut.send(makeEvent(1))
        let connection = try XCTUnwrap(listener.accept())
        XCTAssertEqual(connection.readLines(1), [line(of: makeEvent(1))])

        sut.close()

        XCTAssertTrue(connection.readToTheEnd(), "Expected the client to close its end")
    }
}
