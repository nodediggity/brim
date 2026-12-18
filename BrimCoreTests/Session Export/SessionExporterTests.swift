import BrimCore
import Foundation
import XCTest

@MainActor
final class SessionExporterTests: XCTestCase {
    func test_events_readsTheHistoryFromAMinuteBeforeTheStart() async throws {
        let (sut, store, _) = makeSUT()
        store.stub { $0.retrieval = .success(StoredEvents(events: [ownEvent])) }

        _ = try await sut.events(of: session, foldedKeys: [])

        XCTAssertEqual(store.messages, [.retrieve(since: session.startedAt - 60_000)])
    }

    func test_export_givesTheChosenEventsAsNDJSONAndTheSummaryAsOfTheExport() async throws {
        let (sut, store, _) = makeSUT()
        let other = makeEvent(makeSessionStarted("s2"), origin: origin, timestamp: session.startedAt)
        store.stub { $0.retrieval = .success(StoredEvents(events: [other, ownEvent])) }

        let export = try await prepare(sut)

        XCTAssertEqual(export.events, try EventEncoder.encode([ownEvent]))
        XCTAssertEqual(
            export.summary,
            try SessionSummary.encoded(
                session, foldedKeys: [], title: "Trip planner chat", device: nil, budget: .default, exportedAt: now))
    }

    func test_export_leavesTheCapturedTextOutOfBothFilesUnlessIncluded() async throws {
        let (sut, store, _) = makeSUT()
        let withText = Session(
            key: session.key, isImplicit: false, startedAt: session.startedAt, lastActivity: session.startedAt + 1_000,
            requests: [
                Session.Request(
                    id: "r1", startedAt: session.startedAt, completedAt: session.startedAt + 1_000,
                    text: Event.RequestText(prompt: "Plan a trip", response: "Here's a plan", truncated: true))
            ])
        let completed = makeEvent(
            makeRequestCompleted("s1", "r1", text: Event.RequestText(prompt: "Plan a trip", response: "Here's a plan", truncated: true)),
            origin: origin, timestamp: session.startedAt + 1_000)
        store.stub { $0.retrieval = .success(StoredEvents(events: [ownEvent, completed])) }
        let withoutText = makeEvent(makeRequestCompleted("s1", "r1"), origin: origin, timestamp: session.startedAt + 1_000)

        let left = try await prepare(sut, withText, includeText: false)
        let included = try await prepare(sut, withText, includeText: true)

        XCTAssertEqual(left.events, try EventEncoder.encode([ownEvent, withoutText]))
        XCTAssertFalse(String(decoding: left.summary, as: UTF8.self).contains("Plan a trip"))
        XCTAssertFalse(String(decoding: left.summary, as: UTF8.self).contains("Here's a plan"))
        XCTAssertTrue(String(decoding: left.summary, as: UTF8.self).contains(#""capturedText" : false"#))
        XCTAssertEqual(included.events, try EventEncoder.encode([ownEvent, completed]))
        XCTAssertEqual(
            included.summary,
            try SessionSummary.encoded(
                withText, foldedKeys: [], title: "Trip planner chat", device: nil, budget: .default, exportedAt: now))
    }

    func test_events_failsWhenNothingIsStoredForTheSession() async {
        let (sut, store, _) = makeSUT()
        let other = makeEvent(makeSessionStarted("s2"), origin: origin, timestamp: session.startedAt)
        store.stub { $0.retrieval = .success(StoredEvents(events: [other])) }

        do {
            _ = try await sut.events(of: session, foldedKeys: [])
            XCTFail("Expected nothing stored")
        } catch {
            XCTAssertEqual(error as? SessionExportError, .nothingStored)
        }
    }

    func test_events_deliversTheStoresError() async {
        let (sut, store, _) = makeSUT()
        store.stub { $0.retrieval = .failure(anyError()) }

        await assertThrowsAnyError { _ = try await sut.events(of: session, foldedKeys: []) }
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

    private func makeSUT(
        file: StaticString = #filePath, line: UInt = #line
    ) -> (sut: SessionExporter, store: EventStoreSpy, writer: ExportFileWriterSpy) {
        let (history, store) = makeEventHistory(file: file, line: line)
        let writer = ExportFileWriterSpy()
        let sut = SessionExporter(reader: history, writer: writer)
        trackForMemoryLeaks(writer, file: file, line: line)
        return (sut, store, writer)
    }

    /// Reads the session's events, then exports them.
    private func prepare(_ sut: SessionExporter, _ session: Session? = nil, includeText: Bool = false) async throws -> SessionExport {
        let session = session ?? self.session
        return try sut.export(
            session, events: try await sut.events(of: session, foldedKeys: []), foldedKeys: [], title: "Trip planner chat", device: nil,
            budget: .default, exportedAt: now, includeText: includeText)
    }
}
