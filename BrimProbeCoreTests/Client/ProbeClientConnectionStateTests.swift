import BrimProbeCore
import Synchronization
import XCTest

@MainActor
final class ProbeClientConnectionStateTests: XCTestCase {
    func test_send_withNobodyListeningTellsOnceOfTheFailedConnect() throws {
        let attempts = Mutex(0)
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let sut = makeSUT(path: try makeSocketPath(), backoff: { _ in
            attempts.withLock { $0 += 1 }
            return .milliseconds(10)
        }, stateHandler: { change in changes.withLock { $0.append(change) } })

        sut.send(makeEvent(1))

        XCTAssertTrue(eventually { attempts.withLock { $0 } >= 3 })
        XCTAssertEqual(changes.withLock { $0 }, [.disconnected(reason: "connect: No such file or directory (errno 2)")])
    }

    func test_send_tellsOnceOfTheConnection() throws {
        let path = try makeSocketPath()
        let listener = try TestListener(path: path)
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let sut = makeSUT(path: path, stateHandler: { change in changes.withLock { $0.append(change) } })

        (1...3).map(makeEvent).forEach(sut.send)

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(3).count, 3)
        XCTAssertEqual(changes.withLock { $0 }, [.connected(dropped: 0)])
    }

    func test_connecting_afterDropsTellsOfThem() throws {
        let path = try makeSocketPath()
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let sut = makeSUT(path: path, capacity: 2, stateHandler: { change in changes.withLock { $0.append(change) } })
        (1...5).map(makeEvent).forEach(sut.send)
        XCTAssertEqual(sut.statistics().droppedSinceReport, 3)

        let listener = try TestListener(path: path)

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(3).count, 3)
        XCTAssertEqual(changes.withLock { $0.last }, .connected(dropped: 3))
    }

    func test_send_afterBrimClosesTellsOfTheFailedWriteThenOfTheNewConnection() throws {
        let path = try makeSocketPath()
        let listener = try TestListener(path: path)
        let changes = Mutex<[ProbeClient.ConnectionChange]>([])
        let sut = makeSUT(path: path, stateHandler: { change in changes.withLock { $0.append(change) } })
        sut.send(makeEvent(1))
        let first = try XCTUnwrap(listener.accept())
        XCTAssertEqual(first.readLines(1), [line(of: makeEvent(1))])
        first.close()

        sut.send(makeEvent(2))

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(2), [line(of: makeReport(dropped: 0)), line(of: makeEvent(2))])
        XCTAssertEqual(changes.withLock { $0 }, [
            .connected(dropped: 0),
            .disconnected(reason: "write: Broken pipe (errno 32)"),
            .connected(dropped: 0),
        ])
    }

    // MARK: - Helpers

    private func makeSUT(
        path: String, capacity: Int = ProbeClient.defaultCapacity, backoff: @escaping ProbeClient.Backoff = { _ in .milliseconds(10) },
        stateHandler: @escaping ProbeClient.StateHandler, file: StaticString = #filePath, line: UInt = #line
    ) -> ProbeClient {
        let sut = ProbeClient(path: path, capacity: capacity, backoff: backoff, statusReport: { makeReport(dropped: $0) }, stateHandler: stateHandler)
        trackForMemoryLeaks(sut, file: file, line: line)
        addTeardownBlock { [weak sut] in sut?.close() }
        return sut
    }
}
