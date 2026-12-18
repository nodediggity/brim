import BrimCore
import XCTest

@MainActor
final class ProbeServerReadingTests: XCTestCase {
    func test_eventsSent_arriveInOrder() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        let sent = [makeEvent(makeSessionStarted("1-1")), makeEvent(makeRequestStarted("1-1", "1-1-1"))]

        try client.send(sent)

        let received = await collect(2, from: sut.events)
        XCTAssertEqual(received, sent)
    }

    func test_eventsFromTwoProbes_allArrive() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let first = try connectProbe(to: path)
        let second = try connectProbe(to: path)

        try first.send([makeEvent(makeSessionStarted("1-1"))])
        try second.send([makeEvent(makeSessionStarted("2-1"))])

        let received = await collect(2, from: sut.events)
        XCTAssertEqual(Set(received.map(\.payload)), [makeSessionStarted("1-1"), makeSessionStarted("2-1")])
    }

    func test_aLineSentInParts_arrivesOnceWhole() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        let sent = [makeEvent(makeSessionStarted("1-1")), makeEvent(makeRequestStarted("1-1", "1-1-1"))]
        let lines = try EventEncoder.encode(sent)
        let split = try EventEncoder.encode([sent[0]]).count + 10

        client.send(lines.prefix(split))
        let beforeTheRest = await collect(1, from: sut.events)
        client.send(lines.dropFirst(split))

        let received = await collect(1, from: sut.events)
        XCTAssertEqual(beforeTheRest + received, sent)
        await assertHealth(sut, .running)
    }

    func test_emptyLines_areSkipped() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)

        client.send("\n\n")
        try client.send([makeEvent(makeSessionStarted("1-1"))])

        let received = await collect(1, from: sut.events)
        XCTAssertEqual(received, [makeEvent(makeSessionStarted("1-1"))])
        await assertHealth(sut, .running)
    }

    func test_anUnfinishedLine_isDroppedWhenTheProbeCloses() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)

        try client.send([makeEvent(makeRequestStarted("1-1", "1-1-1"))])
        client.send(#"{"v":1,"ts":"#)
        client.close()

        let received = await collect(1, from: sut.events)
        XCTAssertEqual(received, [makeEvent(makeRequestStarted("1-1", "1-1-1"))])
        await assertHealth(sut, .running)
        try await assertNothingMoreYielded(by: sut, at: path)
    }

    func test_unreadableLines_areSkippedAndDegradeTheSourceWhileTheirProbeIsConnected() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)

        client.send("not json\n")
        await assertHealth(sut, .degraded(.unreadableProbeLines(count: 1)))
        client.send("{}\n")
        try client.send([makeEvent(makeSessionStarted("1-1"))])

        let received = await collect(1, from: sut.events)
        XCTAssertEqual(received, [makeEvent(makeSessionStarted("1-1"))], "Expected the connection read on after unreadable lines")
        await assertHealth(sut, .degraded(.unreadableProbeLines(count: 2)))

        client.close()

        await assertHealth(sut, .running)
    }

    func test_unreadableLines_areCountedAcrossConnectedProbes() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let first = try connectProbe(to: path)
        let second = try connectProbe(to: path)

        first.send("not json\n")
        second.send("not json\nnor this\n")

        await assertHealth(sut, .degraded(.unreadableProbeLines(count: 3)))
        second.close()
        await assertHealth(sut, .degraded(.unreadableProbeLines(count: 1)))
    }

    func test_aLineLongerThanAMebibyte_closesTheConnection() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        let other = try connectProbe(to: path)

        client.send(Data(repeating: UInt8(ascii: "a"), count: 1_048_577))

        XCTAssertTrue(client.isClosedByServer())
        try other.send([makeEvent(makeSessionStarted("2-1"))])
        let received = await collect(1, from: sut.events)
        XCTAssertEqual(received, [makeEvent(makeSessionStarted("2-1"))])
        await assertHealth(sut, .running)
    }

    func test_aLineLongerThanAMebibyte_closesTheConnectionBeforeReadingOn() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        var data = Data(repeating: UInt8(ascii: "a"), count: 1_048_577)
        data.append(UInt8(ascii: "\n"))
        data.append(try EventEncoder.encode([makeEvent(makeSessionStarted("1-1"))]))

        client.send(data)

        XCTAssertTrue(client.isClosedByServer())
        try await assertNothingMoreYielded(by: sut, at: path)
    }

    func test_aLineOfAMebibyte_staysOpen() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)

        client.send(Data(repeating: UInt8(ascii: "a"), count: 1_048_576))
        client.send("\n")
        try client.send([makeEvent(makeSessionStarted("1-1"))])

        let received = await collect(1, from: sut.events)
        XCTAssertEqual(received, [makeEvent(makeSessionStarted("1-1"))])
        await assertHealth(sut, .degraded(.unreadableProbeLines(count: 1)))
    }

    func test_stop_closesTheConnections() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        client.send("not json\n")
        await assertHealth(sut, .degraded(.unreadableProbeLines(count: 1)))

        await sut.stop()

        XCTAssertTrue(client.isClosedByServer())
        await sut.start()
        await assertHealth(sut, .running)
    }
}
