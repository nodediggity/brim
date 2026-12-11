import BrimCore
import XCTest

@MainActor
final class ProbeServerContextSizeTests: XCTestCase {
    func test_theHostSize_isGivenToARequestCompletedWithoutOne() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)

        await sut.setHostContextSize(4096)
        try client.send([makeEvent(makeRequestCompleted("1-1", "1-1-1", usage: exact(10, 5)))])

        let received = await collect(1, from: sut.events)
        XCTAssertEqual(received, [makeEvent(makeRequestCompleted("1-1", "1-1-1", usage: exact(10, 5), contextSize: 4096))])
    }

    func test_aRequestsOwnSize_isKept() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)

        await sut.setHostContextSize(4096)
        try client.send([makeEvent(makeRequestCompleted("1-1", "1-1-1", contextSize: 8192))])

        let received = await collect(1, from: sut.events)
        XCTAssertEqual(received, [makeEvent(makeRequestCompleted("1-1", "1-1-1", contextSize: 8192))])
    }

    func test_otherEvents_areLeftAsSent() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        let sent = [
            makeEvent(makeSessionStarted("1-1")),
            makeEvent(.contextExceeded(.init(session: "1-1"))),
        ]

        await sut.setHostContextSize(4096)
        try client.send(sent)

        let received = await collect(2, from: sut.events)
        XCTAssertEqual(received, sent)
    }

    func test_withoutAHostSize_requestsAreLeftAsSent() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        await sut.setHostContextSize(4096)

        await sut.setHostContextSize(nil)
        try client.send([makeEvent(makeRequestCompleted("1-1", "1-1-1"))])

        let received = await collect(1, from: sut.events)
        XCTAssertEqual(received, [makeEvent(makeRequestCompleted("1-1", "1-1-1"))])
    }
}
