import BrimCore
import XCTest

@MainActor
final class ProbeServerPeerTests: XCTestCase {
    func test_aProbeOfAnotherUser_isClosedUnread() async throws {
        let path = try makeSocketDirectory().appending(path: "Brim/probe.sock").path
        let sut = ProbeServer(path: path, user: geteuid() + 1)
        trackServerForMemoryLeaks(sut)
        await sut.start()
        let client = try connectProbe(to: path)

        try client.send([makeEvent(makeSessionStarted("1-1"))])

        XCTAssertTrue(client.isClosedByServer())
        let received = await collect(1, from: sut.events, timeout: .milliseconds(200))
        XCTAssertEqual(received, [])
    }

    func test_aProbeOfTheUser_isRead() async throws {
        let path = try makeSocketDirectory().appending(path: "Brim/probe.sock").path
        let sut = ProbeServer(path: path, user: geteuid())
        trackServerForMemoryLeaks(sut)
        await sut.start()
        let client = try connectProbe(to: path)

        try client.send([makeEvent(makeSessionStarted("1-1"))])

        let received = await collect(1, from: sut.events)
        XCTAssertEqual(received, [makeEvent(makeSessionStarted("1-1"))])
    }
}
