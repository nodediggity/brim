import BrimCore
import Foundation
import XCTest

@MainActor
final class TrackingExportTests: XCTestCase {
    func test_prepareExport_withoutASessionIsNoneAndReadsNothing() async throws {
        let (sut, store, _) = makeSUT()

        let prepared = try await sut.prepareExport(locale: english)

        XCTAssertNil(prepared)
        XCTAssertEqual(store.messages, [])
    }

    func test_prepareExport_readsTheSessionPickedInThePopover() async throws {
        let (sut, store, _) = makeSUT()
        let (first, second) = (event(makeSessionStarted("s1")), event(makeSessionStarted("s2"), at: nowMs + 1_000))
        [first, second].forEach(sut.apply)
        let picked = try key(of: "s1", in: sut)
        sut.popover.select(picked)
        sut.popover.rename(picked, to: "Trip planner chat")
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second])) }

        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)

        XCTAssertEqual(store.messages, [.retrieve(since: nowMs - 60_000)])
        XCTAssertEqual(prepared.key, picked)
        XCTAssertEqual(prepared.panel.suggestedName, "Notes - Trip planner chat")
    }

    func test_prepareExport_withoutAPickReadsTheMostRecentlyActiveSession() async throws {
        let (sut, store, _) = makeSUT()
        let (first, second) = (event(makeSessionStarted("s1")), event(makeSessionStarted("s2"), at: nowMs + 1_000))
        [first, second].forEach(sut.apply)
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second])) }

        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)

        XCTAssertEqual(prepared.key, try key(of: "s2", in: sut))
    }

    func test_prepareInspectedExport_readsTheInspectedSession() async throws {
        let (sut, store, _) = makeSUT()
        let (first, second) = (event(makeSessionStarted("s1")), event(makeSessionStarted("s2"), at: nowMs + 1_000))
        [first, second].forEach(sut.apply)
        let (inspected, picked) = (try key(of: "s1", in: sut), try key(of: "s2", in: sut))
        sut.popover.select(inspected)
        sut.openInspector()
        sut.popover.select(picked)
        store.stub { $0.retrieval = .success(StoredEvents(events: [first, second])) }

        let result = try await sut.prepareInspectedExport(locale: english)
        let prepared = try XCTUnwrap(result)

        XCTAssertEqual(prepared.key, inspected)
    }

    func test_prepareInspectedExport_withoutAnInspectedSessionIsNone() async throws {
        let (sut, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))

        let prepared = try await sut.prepareInspectedExport(locale: english)

        XCTAssertNil(prepared)
    }

    func test_prepareExport_readsAfterTheRetentionAlreadyAskedFor() async throws {
        let (sut, store, _) = makeSUT()
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }

        sut.updateSettings { $0.setRetentionDays(3) }
        _ = try await sut.prepareExport(locale: english)

        XCTAssertEqual(store.messages.last, .retrieve(since: nowMs - 60_000))
        XCTAssertTrue(store.messages.dropLast().contains { if case .deleteEvents = $0 { true } else { false } })
    }

    func test_prepareExport_deliversNothingStored() async throws {
        let (sut, _, _) = makeSUT()
        sut.apply(event(makeSessionStarted("s1")))

        do {
            _ = try await sut.prepareExport(locale: english)
            XCTFail("Expected nothing stored")
        } catch {
            XCTAssertEqual(error as? SessionExportError, .nothingStored)
        }
    }

    func test_writeExport_readsAgainAndWritesTheSessionAsOfSavingInTheFolder() async throws {
        let (sut, store, time) = makeSUT()
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)
        let later = event(completed("s1", "r1", tokens: 2_100), at: nowMs + 1_000)
        sut.apply(later)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started, later])) }
        time.advance(by: .seconds(60))
        let folder = try makeTemporaryDirectory().appendingPathComponent("Run")

        let written = try await sut.writeExport(prepared, to: folder, locale: english)

        let (eventsURL, summaryURL) = (folder.appendingPathComponent("Run.ndjson"), folder.appendingPathComponent("Run.summary.json"))
        XCTAssertEqual(written, [eventsURL, summaryURL])
        XCTAssertEqual(store.messages, [.retrieve(since: nowMs - 60_000), .retrieve(since: nowMs - 60_000)])
        XCTAssertEqual(try Data(contentsOf: eventsURL), try EventEncoder.encode([started, later]))
        let summary = try XCTUnwrap(try JSONSerialization.jsonObject(with: Data(contentsOf: summaryURL)) as? [String: Any])
        XCTAssertEqual(summary["exportedAt"] as? String, "2027-01-15T08:01:00Z")
    }

    func test_writeExport_ofASessionDeletedSincePreparedDeliversNothingStoredAndWritesNothing() async throws {
        let (sut, store, _) = makeSUT()
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let result = try await sut.prepareExport(locale: english)
        let prepared = try XCTUnwrap(result)
        let folder = try makeTemporaryDirectory().appendingPathComponent("Run")

        sut.deleteAllData()

        do {
            _ = try await sut.writeExport(prepared, to: folder, locale: english)
            XCTFail("Expected nothing stored")
        } catch {
            XCTAssertEqual(error as? SessionExportError, .nothingStored)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.path))
    }

    func test_writeExport_summarisesWithTheTitleTheSimulatorAndTheSettingsThresholds() async throws {
        let (sut, store, _) = makeSUT()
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
        let folder = try makeTemporaryDirectory().appendingPathComponent("Run")

        _ = try await sut.writeExport(prepared, to: folder, locale: english)

        let data = try Data(contentsOf: folder.appendingPathComponent("Run.summary.json"))
        let summary = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(summary["title"] as? String, "Trip planner chat")
        XCTAssertEqual((summary["device"] as? [String: Any])?["name"] as? String, "iPhone 17 Pro")
        XCTAssertEqual(summary["level"] as? String, "warning")
        XCTAssertEqual(summary["exportedAt"] as? String, "2027-01-15T08:00:00Z")
    }

    func test_export_savesThePopoversSessionThroughTheView() async throws {
        let (sut, store, _) = makeSUT()
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let view = ExportViewSpy()
        view.destination = try makeTemporaryDirectory().appendingPathComponent("Run")

        await sut.export(view: view, locale: english)

        XCTAssertEqual(view.asked, 1)
        XCTAssertEqual(view.revealed.map { $0.map(\.lastPathComponent) }, [["Run.ndjson", "Run.summary.json"]])
    }

    func test_export_whileOneIsInProgressDoesNothing() async throws {
        let (sut, store, _) = makeSUT()
        let started = event(makeSessionStarted("s1"))
        sut.apply(started)
        sut.openInspector()
        store.stub { $0.retrieval = .success(StoredEvents(events: [started])) }
        let (first, second) = (ExportViewSpy(holds: true), ExportViewSpy())
        let running = Task { await sut.export(view: first, locale: english) }
        await assertEventually { first.asked == 1 }

        await sut.export(view: second, locale: english)
        await sut.exportInspected(view: second, locale: english)

        XCTAssertEqual(second.asked, 0)
        first.release()
        await running.value
        await sut.exportInspected(view: second, locale: english)
        XCTAssertEqual(second.asked, 1)
    }

    // MARK: - Helpers

    private final class ExportViewSpy: ExportView {
        private(set) var asked = 0
        private(set) var revealed: [[URL]] = []
        var destination: URL?
        private let holds: Bool
        private var held: CheckedContinuation<Void, Never>?

        init(holds: Bool = false) {
            self.holds = holds
        }

        func chooseDestination(_ panel: ExportPanelViewModel) async -> URL? {
            asked += 1
            if holds { await withCheckedContinuation { held = $0 } }
            return destination
        }

        func release() {
            held?.resume()
            held = nil
        }

        func showFailure(_ alert: ExportAlertViewModel) {}

        func reveal(_ urls: [URL]) {
            revealed.append(urls)
        }
    }

    private let nowMs: Double = 1_800_000_000_000
    private let english = Locale(identifier: "en_GB")

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: Tracking, store: EventStoreSpy, time: TimeSpy) {
        let store = EventStoreSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let history = EventHistory(store: store, now: { time.now() })
        let sut = Tracking(
            menuBar: MenuBarGlyphViewSpy(), history: history, names: SessionNamesStoreSpy(), settings: SettingsStoreSpy(),
            inspectorView: InspectorViewStoreSpy(), now: { time.now() }, storeFailed: { _ in })
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(history, file: file, line: line)
        return (sut, store, time)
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
