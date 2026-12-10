import BrimCore
import Foundation
import XCTest

@MainActor
final class TrackingExportTests: XCTestCase {
    func test_prepareExport_withoutASessionIsNoneAndReadsNothing() async throws {
        let (sut, store) = makeSUT()

        let prepared = try await sut.prepareExport(locale: english)

        XCTAssertNil(prepared)
        XCTAssertEqual(store.messages, [])
    }

    func test_prepareExport_readsTheSessionPickedInThePopover() async throws {
        let (sut, store) = makeSUT()
        let (first, second) = (event(makeSessionStarted("s1")), event(makeSessionStarted("s2"), at: nowMs + 1_000))
        [first, second].forEach(sut.apply)
        let picked = try key(of: "s1", in: sut)
        sut.popover.select(picked)
        sut.popover.rename(picked, to: "Trip planner chat")
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second])) }

        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)

        XCTAssertEqual(store.messages, [.retrieve(since: nowMs - 60_000)])
        XCTAssertEqual(prepared.panel.suggestedName, "Notes - Trip planner chat")
        XCTAssertEqual(prepared.export.events, try EventEncoder.encode([first]))
    }

    func test_prepareExport_withoutAPickReadsTheMostRecentlyActiveSession() async throws {
        let (sut, store) = makeSUT()
        let (first, second) = (event(makeSessionStarted("s1")), event(makeSessionStarted("s2"), at: nowMs + 1_000))
        [first, second].forEach(sut.apply)
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second])) }

        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)

        XCTAssertEqual(prepared.export.events, try EventEncoder.encode([second]))
    }

    func test_prepareInspectedExport_readsTheInspectedSession() async throws {
        let (sut, store) = makeSUT()
        let (first, second) = (event(makeSessionStarted("s1")), event(makeSessionStarted("s2"), at: nowMs + 1_000))
        [first, second].forEach(sut.apply)
        let (inspected, picked) = (try key(of: "s1", in: sut), try key(of: "s2", in: sut))
        sut.popover.select(inspected)
        sut.openInspector()
        sut.popover.select(picked)
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second])) }

        let result = try await sut.prepareInspectedExport(locale: english)
        let prepared = try XCTUnwrap(result)

        XCTAssertEqual(prepared.export.events, try EventEncoder.encode([first]))
    }

    func test_prepareInspectedExport_withoutAnInspectedSessionIsNone() async throws {
        let (sut, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))

        let prepared = try await sut.prepareInspectedExport(locale: english)

        XCTAssertNil(prepared)
    }

    func test_prepareExport_summarisesWithTheTitleTheSimulatorAndTheSettingsThresholds() async throws {
        let (sut, store) = makeSUT()
        let origin = Event.Origin(udid: "SIM-A", pid: 4242, process: "Notes")
        let started = event(makeSessionStarted("s1"), origin: origin)
        sut.apply(started)
        sut.apply(event(completed("s1", "r1", tokens: 2_100), origin: origin))
        sut.updateSettings { $0.setWarning(50) }
        let (updates, monitor) = AsyncStream<[SimulatorDevice]>.makeStream()
        sut.watchSimulators(updates)
        monitor.yield([makeDevice(udid: "SIM-A", name: "iPhone 17 Pro", state: "Booted")])
        await assertEventually { !sut.popoverState.simulators.isEmpty }
        sut.popover.rename(try key(of: "s1", in: sut), to: "Trip planner chat")
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }

        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)

        let summary = try XCTUnwrap(try JSONSerialization.jsonObject(with: prepared.export.summary) as? [String: Any])
        XCTAssertEqual(summary["title"] as? String, "Trip planner chat")
        XCTAssertEqual((summary["device"] as? [String: Any])?["name"] as? String, "iPhone 17 Pro")
        XCTAssertEqual(summary["level"] as? String, "warning")
        XCTAssertEqual(summary["exportedAt"] as? String, "2027-01-15T08:00:00Z")
    }

    func test_prepareExport_deliversNothingStored() async throws {
        let (sut, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))

        do {
            _ = try await sut.prepareExport(locale: english)
            XCTFail("Expected nothing stored")
        } catch {
            XCTAssertEqual(error as? SessionExportError, .nothingStored)
        }
    }

    func test_writeExport_writesTheEventsAndTheSummaryInTheFolder() throws {
        let (sut, _) = makeSUT()
        let folder = try makeTemporaryDirectory().appendingPathComponent("Run")
        let prepared = PreparedExport(
            panel: ExportPanelViewModel(title: "", message: "", suggestedName: ""),
            export: SessionExport(events: Data("events".utf8), summary: Data("summary".utf8)))

        let written = try sut.writeExport(prepared, to: folder)

        let url = folder.appendingPathComponent("Run.ndjson")
        let summaryURL = folder.appendingPathComponent("Run.summary.json")
        XCTAssertEqual(written, [url, summaryURL])
        XCTAssertEqual(try Data(contentsOf: url), Data("events".utf8))
        XCTAssertEqual(try Data(contentsOf: summaryURL), Data("summary".utf8))
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000
    private let english = Locale(identifier: "en_GB")

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: Tracking, store: EventStoreSpy) {
        let store = EventStoreSpy()
        let nowMs = nowMs
        let history = EventHistory(store: store, now: { Date(timeIntervalSince1970: nowMs / 1000) })
        let sut = Tracking(
            menuBar: MenuBarGlyphViewSpy(), history: history, names: SessionNamesStoreSpy(), settings: SettingsStoreSpy(),
            inspectorView: InspectorViewStoreSpy(), now: { Date(timeIntervalSince1970: nowMs / 1000) }, storeFailed: { _ in })
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(history, file: file, line: line)
        return (sut, store)
    }

    private func key(of session: SessionID, in sut: Tracking, file: StaticString = #filePath, line: UInt = #line) throws -> Session.Key {
        try XCTUnwrap(sut.popover.screen.sessions.first { $0.key.session == session }?.key, file: file, line: line)
    }

    private func completed(_ session: SessionID, _ request: RequestID, tokens: Int) -> Event.Payload {
        makeRequestCompleted(session, request, usage: Event.TokenUsage(input: tokens, output: 0, total: tokens, exactness: .exact), contextSize: 4096)
    }

    private func event(
        _ payload: Event.Payload, origin: Event.Origin = Event.Origin(pid: 4242, process: "Notes"), at timestamp: Double? = nil
    ) -> Event {
        makeEvent(payload, origin: origin, source: .log, timestamp: timestamp ?? nowMs)
    }
}
