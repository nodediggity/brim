import BrimCore
import Foundation
import Synchronization
import XCTest

@MainActor
final class EventRecorderTests: XCTestCase {
    func test_save_keepsTheEventsInArrivalOrder() async {
        let (sut, archive, _, _) = makeSUT()
        let events = (1...20).map { makeEvent(makeRequestStarted("s1", RequestID(rawValue: "r\($0)")), timestamp: nowMs) }

        events.forEach(sut.save)

        await assertEventually { archive.messages == events.map(ArchiveSpy.Message.save) }
    }

    func test_save_whenASaveFailsReportsItAndSavesLaterEvents() async {
        let (sut, archive, failures, _) = makeSUT()
        let first = makeEvent(makeSessionStarted("s1"), timestamp: nowMs)
        let second = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)
        archive.saveError = anyError()

        sut.save(first)
        await assertEventually { failures.errors.count == 1 }
        archive.saveError = nil
        sut.save(second)

        await assertEventually { archive.messages == [.save(first), .save(second)] }
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
    }

    func test_restore_givesTheArchivedEventsAndKeepsTheirCounts() async {
        let (sut, archive, _, _) = makeSUT()
        let stored = StoredEvents(events: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)], unreadable: 3)
        archive.restoreResult = .success(stored)

        let restored = await sut.restore(retentionDays: 2)

        XCTAssertEqual(restored, stored)
        XCTAssertEqual(sut.restored.events, 1)
        XCTAssertEqual(sut.restored.unreadable, 3)
        XCTAssertEqual(archive.messages, [.restore(retentionDays: 2)])
    }

    func test_restore_whenItFailsReportsTheFailureAndGivesNothing() async {
        let (sut, archive, failures, _) = makeSUT()
        archive.restoreResult = .failure(anyError())

        let restored = await sut.restore(retentionDays: 7)

        XCTAssertNil(restored)
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
        XCTAssertEqual(sut.restored.events, 0)
        XCTAssertEqual(sut.restored.unreadable, 0)
    }

    func test_restore_givesTheEventsOnlyOnce() async {
        let (sut, archive, _, _) = makeSUT()
        archive.restoreResult = .success(StoredEvents(events: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)]))

        _ = await sut.restore(retentionDays: 7)
        let second = await sut.restore(retentionDays: 7)

        XCTAssertNil(second)
        XCTAssertEqual(archive.messages, [.restore(retentionDays: 7)])
    }

    func test_applyRetentionIfDue_appliesItOnceADayFromLaunch() async {
        let (sut, archive, _, time) = makeSUT()

        time.advance(by: .seconds(86_399))
        sut.applyRetentionIfDue(days: 3)
        time.advance(by: .seconds(1))
        sut.applyRetentionIfDue(days: 3)
        await assertEventually { archive.messages.count == 1 }
        time.advance(by: .seconds(86_399))
        sut.applyRetentionIfDue(days: 3)
        time.advance(by: .seconds(1))
        sut.applyRetentionIfDue(days: 3)

        await assertEventually { archive.messages.count == 2 }
        XCTAssertEqual(archive.messages, [.applyRetention(days: 3), .applyRetention(days: 3)])
    }

    func test_applyRetentionIfDue_whenItFailsReportsTheFailure() async {
        let (sut, archive, failures, time) = makeSUT()
        archive.retentionError = anyError()

        time.advance(by: .seconds(86_400))
        sut.applyRetentionIfDue(days: 7)

        await assertEventually { failures.errors.count == 1 }
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
    }

    // MARK: - Helpers

    private let nowMs: Double = 1_800_000_000_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: EventRecorder, archive: ArchiveSpy, failures: StoreFailureSpy, time: TimeSpy) {
        let archive = ArchiveSpy()
        let time = TimeSpy(now: Date(timeIntervalSince1970: nowMs / 1000))
        let failures = StoreFailureSpy()
        let sut = EventRecorder(history: archive, now: { time.now() }, failed: failures.report)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(archive, file: file, line: line)
        return (sut, archive, failures, time)
    }

    private final class ArchiveSpy: EventArchive {
        enum Message: Equatable {
            case save(Event)
            case restore(retentionDays: Int)
            case applyRetention(days: Int)
        }

        private struct State {
            var messages: [Message] = []
            var saveError: AnyError?
            var restoreResult: Result<StoredEvents, AnyError> = .success(StoredEvents(events: []))
            var retentionError: AnyError?
        }

        private let state = Mutex(State())
        let storagePolicy = StoragePolicy()

        var messages: [Message] { state.withLock { $0.messages } }
        var saveError: AnyError? {
            get { state.withLock { $0.saveError } }
            set { state.withLock { $0.saveError = newValue } }
        }
        var restoreResult: Result<StoredEvents, AnyError> {
            get { state.withLock { $0.restoreResult } }
            set { state.withLock { $0.restoreResult = newValue } }
        }
        var retentionError: AnyError? {
            get { state.withLock { $0.retentionError } }
            set { state.withLock { $0.retentionError = newValue } }
        }

        func save(_ event: Event) throws {
            try state.withLock {
                $0.messages.append(.save(event))
                if let error = $0.saveError { throw error }
            }
        }

        func setCaptureText(_ captureText: Bool) -> Int { 0 }

        func restore(retentionDays: Int) throws -> StoredEvents {
            try state.withLock {
                $0.messages.append(.restore(retentionDays: retentionDays))
                return try $0.restoreResult.get()
            }
        }

        func applyRetention(days: Int) throws {
            try state.withLock {
                $0.messages.append(.applyRetention(days: days))
                if let error = $0.retentionError { throw error }
            }
        }
    }
}
