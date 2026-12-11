import BrimProbeCore
import XCTest

@MainActor
final class ProbeClientSendingTests: XCTestCase {
    func test_send_writesEachEventAsALineInOrderOverOneConnection() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path)
        let events = (1...200).map(makeEvent)

        events.forEach(sut.send)

        let connection = try XCTUnwrap(listener.accept())
        XCTAssertEqual(connection.readLines(200), events.map(line(of:)))
        XCTAssertNil(listener.accept(timeout: .milliseconds(50)), "Expected one connection")
        XCTAssertEqual(sut.statistics(), .init(isConnected: true, queued: 0, sent: 200, droppedSinceReport: 0))
    }

    func test_init_connectsOnlyOnceThereIsSomethingToSend() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path)

        XCTAssertNil(listener.accept(timeout: .milliseconds(100)))

        sut.send(makeEvent(1))
        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(1), [line(of: makeEvent(1))])
    }

    func test_statistics_withNobodyListeningCountsWhatsQueued() throws {
        let sut = makeSUT(path: try makeSocketPath())

        (1...3).map(makeEvent).forEach(sut.send)

        XCTAssertEqual(sut.statistics(), .init(isConnected: false, queued: 3, sent: 0, droppedSinceReport: 0))
    }

    func test_send_withNobodyListeningKeepsOnlyTheNewestAndCountsTheDrops() throws {
        let sut = makeSUT(path: try makeSocketPath(), capacity: 2)

        (1...5).map(makeEvent).forEach(sut.send)

        XCTAssertEqual(sut.statistics(), .init(isConnected: false, queued: 2, sent: 0, droppedSinceReport: 3))
    }

    func test_send_toAPathTooLongForASocketKeepsWhatsQueued() {
        let sut = makeSUT(path: "/tmp/" + String(repeating: "a", count: 200))

        sut.send(makeEvent(1))

        XCTAssertEqual(sut.statistics(), .init(isConnected: false, queued: 1, sent: 0, droppedSinceReport: 0))
    }

    func test_close_discardsWhatsQueuedAndLaterSends() throws {
        let sut = makeSUT(path: try makeSocketPath())
        (1...3).map(makeEvent).forEach(sut.send)

        sut.close()
        sut.send(makeEvent(4))

        XCTAssertEqual(sut.statistics(), .init(isConnected: false, queued: 0, sent: 0, droppedSinceReport: 0))
    }

    func test_close_disconnects() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path)
        sut.send(makeEvent(1))
        let connection = try XCTUnwrap(listener.accept())
        XCTAssertEqual(connection.readLines(1), [line(of: makeEvent(1))])

        sut.close()

        XCTAssertTrue(connection.isClosedByClient())
        XCTAssertFalse(sut.statistics().isConnected)
    }

    // MARK: - Helpers

    private func makeSUT(path: String, capacity: Int = ProbeClient.defaultCapacity, file: StaticString = #filePath, line: UInt = #line) -> ProbeClient {
        let sut = ProbeClient(path: path, capacity: capacity, backoff: { _ in .milliseconds(10) }, statusReport: { _ in makeEvent(0) })
        trackForMemoryLeaks(sut, file: file, line: line)
        addTeardownBlock { [weak sut] in sut?.close() }
        return sut
    }
}
