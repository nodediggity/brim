import Foundation
import Synchronization
import XCTest
import BrimCore

@MainActor
final class SessionExporterTests: XCTestCase {
    func test_prepare_readsTheHistoryFromAMinuteBeforeTheStart() async throws {
        let (sut, store, _) = makeSUT()
        store.stub { $0.retrieval = .success(StoredEvents(events: [ownEvent])) }

        _ = try await prepare(sut)

        XCTAssertEqual(store.messages, [.retrieve(since: session.startedAt - 60_000)])
    }

    func test_prepare_givesTheChosenEventsAsNDJSONAndTheSummaryAsOfTheExport() async throws {
        let (sut, store, _) = makeSUT()
        let other = makeEvent(makeSessionStarted("s2"), origin: origin, timestamp: session.startedAt)
        store.stub { $0.retrieval = .success(StoredEvents(events: [other, ownEvent])) }

        let export = try await prepare(sut)

        XCTAssertEqual(export.events, try EventEncoder.encode([ownEvent]))
        XCTAssertEqual(export.summary, try SessionSummary.encoded(
            session, foldedKeys: [], title: "Trip planner chat", device: nil, budget: .default, exportedAt: now))
    }

    func test_prepare_failsWhenNothingIsStoredForTheSession() async {
        let (sut, store, _) = makeSUT()
        let other = makeEvent(makeSessionStarted("s2"), origin: origin, timestamp: session.startedAt)
        store.stub { $0.retrieval = .success(StoredEvents(events: [other])) }

        do {
            _ = try await prepare(sut)
            XCTFail("Expected nothing stored")
        } catch {
            XCTAssertEqual(error as? SessionExportError, .nothingStored)
        }
    }

    func test_prepare_deliversTheStoresError() async {
        let (sut, store, _) = makeSUT()
        store.stub { $0.retrieval = .failure(anyError()) }

        await assertThrowsAnyError { _ = try await prepare(sut) }
    }

    func test_write_makesTheFolderThenWritesTheEventsThenTheSummaryInIt() throws {
        let (sut, _, writer) = makeSUT()

        let written = try sut.write(anyExport, to: folder)

        XCTAssertEqual(written, [eventsURL, summaryURL])
        XCTAssertEqual(writer.actions, [.createFolder(folder), .write(anyExport.events, eventsURL), .write(anyExport.summary, summaryURL)])
    }

    func test_write_writesNothingWhenTheFolderCantBeMade() {
        let (sut, _, writer) = makeSUT()
        writer.failures = [folder]

        XCTAssertThrowsError(try sut.write(anyExport, to: folder))
        XCTAssertEqual(writer.actions, [.createFolder(folder)])
    }

    func test_write_stopsWhenTheEventsFailToWrite() {
        let (sut, _, writer) = makeSUT()
        writer.failures = [eventsURL]

        XCTAssertThrowsError(try sut.write(anyExport, to: folder))
        XCTAssertEqual(writer.actions, [.createFolder(folder), .write(anyExport.events, eventsURL)])
    }

    func test_write_deliversTheSummarysFailureAfterWritingTheEvents() {
        let (sut, _, writer) = makeSUT()
        writer.failures = [summaryURL]

        XCTAssertThrowsError(try sut.write(anyExport, to: folder))
        XCTAssertEqual(writer.actions, [.createFolder(folder), .write(anyExport.events, eventsURL), .write(anyExport.summary, summaryURL)])
    }

    // MARK: - Helpers

    private let now = Date(timeIntervalSince1970: 1_800_000_120)
    private let origin = Event.Origin(udid: "SIM-A", pid: 4242)
    private let session = Session(
        key: Session.Key(udid: "SIM-A", pid: 4242, session: "s1"), isImplicit: false, startedAt: 1_800_000_000_000, lastActivity: 1_800_000_000_000)
    private var ownEvent: Event { makeEvent(makeSessionStarted("s1"), origin: origin, timestamp: session.startedAt) }
    private let anyExport = SessionExport(events: Data("events".utf8), summary: Data("summary".utf8))
    private let folder = URL(fileURLWithPath: "/tmp/Run")
    private let eventsURL = URL(fileURLWithPath: "/tmp/Run/Run.ndjson")
    private let summaryURL = URL(fileURLWithPath: "/tmp/Run/Run.summary.json")

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: SessionExporter, store: EventStoreSpy, writer: FileWriterSpy) {
        let (history, store) = makeEventHistory(file: file, line: line)
        let writer = FileWriterSpy()
        let sut = SessionExporter(history: history, writer: writer)
        trackForMemoryLeaks(writer, file: file, line: line)
        return (sut, store, writer)
    }

    private func prepare(_ sut: SessionExporter) async throws -> SessionExport {
        try await sut.prepare(session, foldedKeys: [], title: "Trip planner chat", device: nil, budget: .default, exportedAt: now)
    }

    private final class FileWriterSpy: ExportFileWriter {
        enum Action: Equatable {
            case createFolder(URL)
            case write(Data, URL)
        }

        private let state = Mutex<(actions: [Action], failures: Set<URL>)>(([], []))

        var actions: [Action] { state.withLock { $0.actions } }

        var failures: Set<URL> {
            get { state.withLock { $0.failures } }
            set { state.withLock { $0.failures = newValue } }
        }

        func createFolder(at url: URL) throws {
            try record(.createFolder(url), at: url)
        }

        func write(_ data: Data, to url: URL) throws {
            try record(.write(data, url), at: url)
        }

        private func record(_ action: Action, at url: URL) throws {
            let fails = state.withLock { $0.actions.append(action); return $0.failures.contains(url) }
            if fails { throw anyError() }
        }
    }
}
