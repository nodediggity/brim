import BrimCore
import XCTest

@MainActor
final class ProbeServerSessionEndTests: XCTestCase {
    func test_aProbeClosing_endsItsOpenSessionsInStartOrderFromItsLastOrigin() async throws {
        let (sut, path) = try await makeListeningProbeServer(now: Date(timeIntervalSince1970: 1_760_178_100))
        let client = try connectProbe(to: path)
        let sent = [
            makeEvent(makeSessionStarted("1-1")), makeEvent(makeSessionStarted("1-2")), makeEvent(makeSessionStarted("1-3")),
            makeEvent(.sessionEnded(.init(session: "1-2"))), makeEvent(makeSessionStarted("1-1")),
            makeEvent(makeRequestStarted("1-3", "1-3-1"), origin: laterOrigin),
        ]
        try client.send(sent)
        _ = await collect(sent.count, from: sut.events)

        client.close()

        let ended = await collect(2, from: sut.events)
        try await assertNothingMoreYielded(by: sut, at: path)
        XCTAssertEqual(
            ended,
            [
                Event(timestamp: 1_760_178_100_000, source: .probe, origin: laterOrigin, payload: .sessionEnded(.init(session: "1-1"))),
                Event(timestamp: 1_760_178_100_000, source: .probe, origin: laterOrigin, payload: .sessionEnded(.init(session: "1-3"))),
            ])
    }

    func test_aProbeClosing_endsOnlyItsOwnSessions() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let first = try connectProbe(to: path)
        let second = try connectProbe(to: path)
        try first.send([makeEvent(makeSessionStarted("1-1"))])
        try second.send([makeEvent(makeSessionStarted("2-1"), origin: laterOrigin)])
        _ = await collect(2, from: sut.events)

        second.close()

        let ended = await collect(1, from: sut.events)
        XCTAssertEqual(ended.map(\.payload), [.sessionEnded(.init(session: "2-1"))])
        try await assertNothingMoreYielded(by: sut, at: path)
    }

    func test_aProbeThatSentNoEvent_endsNothingWhenItCloses() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        client.send("not json\n")
        await assertHealth(sut, .degraded(.unreadableProbeLines(count: 1)))

        client.close()

        await assertHealth(sut, .running)
        try await assertNothingMoreYielded(by: sut, at: path)
    }

    func test_aLineTooLong_endsTheProbesOpenSessions() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        try client.send([makeEvent(makeSessionStarted("1-1"))])
        _ = await collect(1, from: sut.events)

        client.send(Data(repeating: UInt8(ascii: "a"), count: 1_048_577))

        let ended = await collect(1, from: sut.events)
        XCTAssertEqual(ended.map(\.payload), [.sessionEnded(.init(session: "1-1"))])
    }

    func test_stop_endsTheOpenSessionsOfEveryProbe() async throws {
        let (sut, path) = try await makeListeningProbeServer(now: Date(timeIntervalSince1970: 1_760_178_100))
        let first = try connectProbe(to: path)
        let second = try connectProbe(to: path)
        try first.send([makeEvent(makeSessionStarted("1-1"))])
        try second.send([makeEvent(makeSessionStarted("2-1"), origin: laterOrigin)])
        _ = await collect(2, from: sut.events)

        await sut.stop()

        XCTAssertTrue(first.isClosedByServer())
        let ended = await collect(2, from: sut.events)
        XCTAssertEqual(
            Set(ended),
            [
                Event(timestamp: 1_760_178_100_000, source: .probe, origin: Event.Origin(pid: 4242), payload: .sessionEnded(.init(session: "1-1"))),
                Event(timestamp: 1_760_178_100_000, source: .probe, origin: laterOrigin, payload: .sessionEnded(.init(session: "2-1"))),
            ])
    }

    func test_stop_publishesIdleOnceWhateverItsProbesHealth() async throws {
        let healthUpdates: AsyncStream<SourceHealth>
        let client: ProbeClient
        do {
            let (sut, path) = try await makeListeningProbeServer()
            healthUpdates = sut.healthUpdates
            client = try connectProbe(to: path)
            try client.send([makeEvent(.probeStatus(.init(state: .degraded)))])
            _ = await first(in: healthUpdates) { $0 == .degraded(.probeDegraded(app: nil, detail: nil)) }

            await sut.stop()
        }

        let published = await allElements(of: healthUpdates)
        XCTAssertEqual(published, [.idle], "Expected every update after the probe's, the stream finishing as the server goes")
    }

    func test_startWhileListening_endsTheOpenSessions() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        try client.send([makeEvent(makeSessionStarted("1-1"))])
        _ = await collect(1, from: sut.events)

        await sut.start()

        let ended = await collect(1, from: sut.events)
        XCTAssertEqual(ended.map(\.payload), [.sessionEnded(.init(session: "1-1"))])
    }

    // MARK: - Helpers

    private let laterOrigin = Event.Origin(udid: "SIM-1", pid: 4242, bundleID: "com.example.app", process: "App")
}
