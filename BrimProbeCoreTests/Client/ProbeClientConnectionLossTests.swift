import BrimProbeCore
import Synchronization
import XCTest

@MainActor
final class ProbeClientConnectionLossTests: XCTestCase {
    func test_send_neverBlocksAgainstAListenerThatNeverAccepts() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path, capacity: 4_000)
        let start = ContinuousClock.now

        (1...2_000).map(makeLargeEvent).forEach(sut.send)
        let statistics = sut.statistics()

        XCTAssertLessThan(ContinuousClock.now - start, .seconds(1))
        XCTAssertTrue(statistics.isConnected)
        XCTAssertEqual(statistics.queued + statistics.sent, 2_000, "Expected nothing lost while the socket is full")
    }

    func test_send_onAFullSocketResumesOnceBrimReads() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path)
        let events = (1...300).map(makeLargeEvent)
        events.forEach(sut.send)
        XCTAssertGreaterThan(sut.statistics().queued, 0, "Expected the socket to fill")

        let connection = try XCTUnwrap(listener.accept())

        XCTAssertEqual(connection.readLines(300), events.map(line(of:)))
        XCTAssertEqual(sut.statistics().sent, 300)
    }

    func test_deinit_whileWaitingForRoomLetsTheClientGoAndCloses() throws {
        let listener = try TestListener(path: makeSocketPath())
        var sut: ProbeClient? = ProbeClient(path: listener.path, backoff: { _ in .milliseconds(10) }, statusReport: { makeReport(dropped: $0) })
        weak let released = sut
        (1...300).map(makeLargeEvent).forEach { sut?.send($0) }
        XCTAssertGreaterThan(sut?.statistics().queued ?? 0, 0, "Expected the socket to fill")
        let connection = try XCTUnwrap(listener.accept())

        sut = nil

        XCTAssertTrue(eventually { released == nil }, "Expected nothing to hold the client")
        XCTAssertTrue(connection.readToTheEnd(), "Expected the client to close its end")
    }

    func test_send_afterBrimClosesTheConnectionReconnectsWithAReportFirst() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path)
        sut.send(makeEvent(1))
        let first = try XCTUnwrap(listener.accept())
        XCTAssertEqual(first.readLines(1), [line(of: makeEvent(1))])
        first.close()

        sut.send(makeEvent(2))

        XCTAssertEqual(try XCTUnwrap(listener.accept()).readLines(2), [line(of: makeReport(dropped: 0)), line(of: makeEvent(2))])
    }

    func test_send_resendsTheLineInFlightWholeAfterBrimCloses() throws {
        let listener = try TestListener(path: makeSocketPath())
        let sut = makeSUT(path: listener.path)
        let events = (1...300).map(makeLargeEvent)
        events.forEach(sut.send)
        let first = try XCTUnwrap(listener.accept())
        XCTAssertEqual(first.readLines(10).count, 10)

        first.close()

        let lines = try XCTUnwrap(listener.accept()).readLines(400, timeout: .seconds(2))
        XCTAssertEqual(lines.first, line(of: makeReport(dropped: 0)))
        let resumed = try XCTUnwrap(events.firstIndex { line(of: $0) == lines.dropFirst().first })
        XCTAssertEqual(Array(lines.dropFirst()), events[resumed...].map(line(of:)), "Expected whole lines, in order, to the last")
        XCTAssertEqual(sut.statistics().sent, 300, "Expected every line written whole once")
    }

    func test_send_buildsAReportCutOffByBrimClosingAgain() throws {
        let path = try makeSocketPath()
        let reported = Mutex<[Int]>([])
        let sut = makeSUT(path: path, capacity: 2, statusReport: { dropped in
            reported.withLock { $0.append(dropped) }
            return makeLargeReport(dropped: dropped)
        })
        (1...5).map(makeEvent).forEach(sut.send)
        XCTAssertEqual(sut.statistics().droppedSinceReport, 3)
        let listener = try TestListener(path: path)
        let first = try XCTUnwrap(listener.accept())

        first.close()

        let lines = try XCTUnwrap(listener.accept()).readLines(3, timeout: .seconds(5))
        XCTAssertEqual(lines, [line(of: makeLargeReport(dropped: 3)), line(of: makeEvent(4)), line(of: makeEvent(5))])
        XCTAssertEqual(reported.withLock { $0 }, [3, 3])
    }

    func test_send_countsTheAttemptsAgainAfterACompleteWrite() throws {
        let path = try makeSocketPath()
        let attempts = Mutex<[Int]>([])
        let sut = makeSUT(path: path, backoff: { attempt in
            attempts.withLock { $0.append(attempt) }
            return .milliseconds(10)
        })
        sut.send(makeEvent(1))
        XCTAssertTrue(eventually { attempts.withLock { $0.count } >= 2 })
        var listener: TestListener? = try TestListener(path: path)
        XCTAssertEqual(try XCTUnwrap(listener?.accept()).readLines(1), [line(of: makeEvent(1))])
        let before = attempts.withLock { $0.count }

        listener = nil
        sut.send(makeEvent(2))

        XCTAssertTrue(eventually { attempts.withLock { $0.count } > before })
        XCTAssertEqual(attempts.withLock { $0.dropFirst(before).first }, 1)
    }

    func test_send_keepsCountingTheAttemptsWhileBrimClosesBeforeALineIsWhole() throws {
        let path = try makeSocketPath()
        let attempts = Mutex<[Int]>([])
        let sut = makeSUT(path: path, capacity: 1, backoff: { attempt in
            attempts.withLock { $0.append(attempt) }
            return .milliseconds(10)
        }, statusReport: { makeLargeReport(dropped: $0) })
        (1...2).map(makeEvent).forEach(sut.send)
        XCTAssertEqual(sut.statistics().droppedSinceReport, 1)
        let listener = try TestListener(path: path)

        for _ in 1...3 {
            try XCTUnwrap(listener.accept()).close()
        }

        XCTAssertTrue(eventually { attempts.withLock { $0.count } >= 3 })
        XCTAssertEqual(attempts.withLock { Array($0.prefix(3)) }, [1, 2, 3])
    }

    func test_send_keepsCountingTheAttemptsWhileBrimClosesBeforeAnEventIsWhole() throws {
        let path = try makeSocketPath()
        let listener = try TestListener(path: path)
        let attempts = Mutex<[Int]>([])
        let sut = makeSUT(path: path, backoff: { attempt in
            attempts.withLock { $0.append(attempt) }
            return .milliseconds(10)
        })
        sut.send(makeEvent(1))
        let first = try XCTUnwrap(listener.accept())
        XCTAssertEqual(first.readLines(1), [line(of: makeEvent(1))])
        first.close()

        sut.send(makeEvent(2, lineLength: 600_000))
        for _ in 1...3 {
            let connection = try XCTUnwrap(listener.accept())
            XCTAssertEqual(connection.readLines(1), [line(of: makeReport(dropped: 0))])
            connection.close()
        }

        XCTAssertTrue(eventually { attempts.withLock { $0.count } >= 3 })
        XCTAssertEqual(attempts.withLock { Array($0.prefix(3)) }, [1, 2, 3])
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
