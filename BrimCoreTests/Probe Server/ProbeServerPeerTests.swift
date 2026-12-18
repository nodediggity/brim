import BrimCore
import XCTest

@MainActor
final class ProbeServerPeerTests: XCTestCase {
    func test_aProbeOfAnotherUser_isClosedUnread() async throws {
        let path = try makeSocketDirectory().appending(path: "Brim/probe.sock").path
        let events: AsyncStream<Event>
        do {
            let sut = ProbeServer(path: path, user: geteuid() + 1)
            trackServerForMemoryLeaks(sut)
            events = sut.events
            await sut.start()
            let client = try connectProbe(to: path)

            try client.send([makeEvent(makeSessionStarted("1-1"))])

            XCTAssertTrue(client.isClosedByServer())
        }

        let received = await allElements(of: events)
        XCTAssertEqual(received, [], "Expected every event, the stream finishing as the server goes")
    }
}
