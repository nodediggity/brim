import BrimCore
import XCTest

@MainActor
final class ProbeServerProbeHealthTests: XCTestCase {
    func test_aConnectedProbeDegraded_degradesTheSourceNamingItsApp() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)

        try client.send([status(.degraded, detail: "no symbol table for iOS 28.0", origin: app("Notes"))])

        await assertHealth(sut, .degraded(.probeDegraded(app: "Notes", detail: "no symbol table for iOS 28.0")))
    }

    func test_aConnectedProbeDisabled_degradesTheSourceSayingItIsOff() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)

        try client.send([status(.disabled, detail: "BRIM_PROBE_DISABLED=1", origin: app("Notes"))])

        await assertHealth(sut, .degraded(.probeOff(app: "Notes", detail: "BRIM_PROBE_DISABLED=1")))
    }

    func test_theProbesNextStatus_replacesItsLast() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        try client.send([status(.degraded, origin: app("Notes"))])
        await assertHealth(sut, .degraded(.probeDegraded(app: "Notes", detail: nil)))

        try client.send([status(.hooked, origin: app("Notes"))])

        await assertHealth(sut, .running)
    }

    func test_aDegradedProbeClosing_clearsItsHealth() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        try client.send([status(.degraded, origin: app("Notes"))])
        await assertHealth(sut, .degraded(.probeDegraded(app: "Notes", detail: nil)))

        client.close()

        await assertHealth(sut, .running)
    }

    func test_aDegradedProbe_comesBeforeADisabledOne() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let first = try connectProbe(to: path)
        let second = try connectProbe(to: path)

        try first.send([status(.disabled, origin: app("Notes"))])
        await assertHealth(sut, .degraded(.probeOff(app: "Notes", detail: nil)))
        try second.send([status(.degraded, origin: app("Maps"))])

        await assertHealth(sut, .degraded(.probeDegraded(app: "Maps", detail: nil)))
    }

    func test_ofTwoDegradedProbes_theEarliestConnectedIsNamed() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let first = try connectProbe(to: path)
        let second = try connectProbe(to: path)
        try first.send([makeEvent(makeSessionStarted("1-1"), origin: app("Notes"))])
        _ = await collect(1, from: sut.events)

        try second.send([status(.degraded, origin: app("Maps"))])
        await assertHealth(sut, .degraded(.probeDegraded(app: "Maps", detail: nil)))
        try first.send([status(.degraded, origin: app("Notes"))])

        await assertHealth(sut, .degraded(.probeDegraded(app: "Notes", detail: nil)))
    }

    func test_aDegradedProbe_comesBeforeUnreadableLines() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)
        client.send("not json\n")
        await assertHealth(sut, .degraded(.unreadableProbeLines(count: 1)))

        try client.send([status(.degraded, origin: app("Notes"))])

        await assertHealth(sut, .degraded(.probeDegraded(app: "Notes", detail: nil)))
    }

    func test_theApp_isTheProcessElseTheBundleIdentifierElseNone() async throws {
        let (sut, path) = try await makeListeningProbeServer()
        let client = try connectProbe(to: path)

        try client.send([status(.degraded, origin: Event.Origin(pid: 7, bundleID: "com.example.notes"))])
        await assertHealth(sut, .degraded(.probeDegraded(app: "com.example.notes", detail: nil)))
        try client.send([status(.degraded, origin: Event.Origin(pid: 7))])

        await assertHealth(sut, .degraded(.probeDegraded(app: nil, detail: nil)))
    }

    // MARK: - Helpers

    private func status(_ state: Event.ProbeStatus.State, detail: String? = nil, origin: Event.Origin) -> Event {
        makeEvent(.probeStatus(.init(state: state, detail: detail, runtime: "iOS 27.1")), origin: origin)
    }

    private func app(_ process: String) -> Event.Origin {
        Event.Origin(udid: "SIM-1", pid: 7, bundleID: "com.example.\(process.lowercased())", process: process)
    }
}
