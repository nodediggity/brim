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

    func test_prepare_givesTheChosenEventsAsNDJSONAndTheSummaryAsOfNow() async throws {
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

    func test_write_writesTheEventsThenTheSummaryBesideThem() throws {
        let (sut, _, writer) = makeSUT()
        let url = URL(fileURLWithPath: "/tmp/Run.ndjson")
        let summaryURL = URL(fileURLWithPath: "/tmp/Run.summary.json")

        let written = try sut.write(anyExport, to: url)

        XCTAssertEqual(written, [url, summaryURL])
        XCTAssertEqual(writer.writes, [.init(data: anyExport.events, url: url), .init(data: anyExport.summary, url: summaryURL)])
    }

    func test_write_stopsWhenTheEventsFailToWrite() {
        let (sut, _, writer) = makeSUT()
        writer.failures = [URL(fileURLWithPath: "/tmp/Run.ndjson")]

        XCTAssertThrowsError(try sut.write(anyExport, to: URL(fileURLWithPath: "/tmp/Run.ndjson")))
        XCTAssertEqual(writer.writes.count, 1)
    }

    func test_write_deliversTheSummarysFailureAfterWritingTheEvents() {
        let (sut, _, writer) = makeSUT()
        writer.failures = [URL(fileURLWithPath: "/tmp/Run.summary.json")]

        XCTAssertThrowsError(try sut.write(anyExport, to: URL(fileURLWithPath: "/tmp/Run.ndjson")))
        XCTAssertEqual(writer.writes.map(\.url.lastPathComponent), ["Run.ndjson", "Run.summary.json"])
    }

    // MARK: - Helpers

    private let now = Date(timeIntervalSince1970: 1_800_000_120)
    private let origin = Event.Origin(udid: "SIM-A", pid: 4242)
    private let session = Session(
        key: Session.Key(udid: "SIM-A", pid: 4242, session: "s1"), isImplicit: false, startedAt: 1_800_000_000_000, lastActivity: 1_800_000_000_000)
    private var ownEvent: Event { makeEvent(makeSessionStarted("s1"), origin: origin, timestamp: session.startedAt) }
    private let anyExport = SessionExport(events: Data("events".utf8), summary: Data("summary".utf8))

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: SessionExporter, store: EventStoreSpy, writer: FileWriterSpy) {
        let (history, store) = makeEventHistory(file: file, line: line)
        let writer = FileWriterSpy()
        let now = now
        let sut = SessionExporter(history: history, writer: writer, now: { now })
        trackForMemoryLeaks(writer, file: file, line: line)
        return (sut, store, writer)
    }

    private func prepare(_ sut: SessionExporter) async throws -> SessionExport {
        try await sut.prepare(session, foldedKeys: [], title: "Trip planner chat", device: nil, budget: .default)
    }

    private final class FileWriterSpy: ExportFileWriter {
        struct Write: Equatable {
            var data: Data
            var url: URL
        }

        private let state = Mutex<(writes: [Write], failures: Set<URL>)>(([], []))

        var writes: [Write] { state.withLock { $0.writes } }

        var failures: Set<URL> {
            get { state.withLock { $0.failures } }
            set { state.withLock { $0.failures = newValue } }
        }

        func write(_ data: Data, to url: URL) throws {
            let fails = state.withLock { $0.writes.append(Write(data: data, url: url)); return $0.failures.contains(url) }
            if fails { throw anyError() }
        }
    }
}
