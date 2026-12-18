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

        await sut.settled()
        XCTAssertEqual(archive.writes, events.map(ArchiveSpy.Message.save))
    }

    func test_settled_returnsOnceTheJobsAskedForSoFarAreDone() async {
        let (sut, archive, _, _) = makeSUT()
        let event = makeEvent(makeSessionStarted("s1"), timestamp: nowMs)

        sut.save(event)
        sut.deleteAll()
        await sut.settled()

        XCTAssertEqual(archive.messages, [.save(event), .deleteAll])
    }

    func test_save_whenASaveFailsReportsItAndSavesLaterEvents() async {
        let (sut, archive, failures, _) = makeSUT()
        let first = makeEvent(makeSessionStarted("s1"), timestamp: nowMs)
        let second = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)
        archive.saveError = anyError()

        sut.save(first)
        await sut.settled()
        XCTAssertEqual(failures.errors.count, 1)
        archive.saveError = nil
        sut.save(second)

        await sut.settled()
        XCTAssertEqual(archive.writes, [.save(first), .save(second)])
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
    }

    func test_restore_givesTheArchivedEventsAndKeepsTheirCounts() async {
        let (sut, archive, _, _) = makeSUT()
        let stored = StoredEvents(events: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)], unreadable: 3)
        archive.restoreResult = .success(stored)

        let restored = await sut.restore(retention: Retention(days: 3), captureText: false)

        XCTAssertEqual(restored, stored)
        XCTAssertEqual(sut.restored.events, 1)
        XCTAssertEqual(sut.restored.unreadable, 3)
        XCTAssertEqual(archive.messages, [.setRetention(Retention(days: 3)), .restore])
    }

    func test_restore_switchesTheHistoryToTheCaptureSettingFirstWhenItDiffers() async {
        let (sut, archive, _, _) = makeSUT()

        _ = await sut.restore(retention: Retention(days: 3), captureText: true)

        XCTAssertEqual(archive.messages, [.setRetention(Retention(days: 3)), .setCaptureText(true), .restore])
    }

    func test_restore_whenItFailsReportsTheFailureAndGivesNothing() async {
        let (sut, archive, failures, _) = makeSUT()
        archive.restoreResult = .failure(anyError())

        let restored = await sut.restore(retention: Retention(), captureText: false)

        XCTAssertNil(restored)
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
        XCTAssertEqual(sut.restored.events, 0)
        XCTAssertEqual(sut.restored.unreadable, 0)
    }

    func test_restore_givesTheEventsOnlyOnce() async {
        let (sut, archive, _, _) = makeSUT()
        archive.restoreResult = .success(StoredEvents(events: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)]))

        _ = await sut.restore(retention: Retention(), captureText: false)
        let second = await sut.restore(retention: Retention(), captureText: false)

        XCTAssertNil(second)
        XCTAssertEqual(archive.messages, [.setRetention(Retention()), .restore])
    }

    func test_applyRetentionIfDue_appliesItOnceADayFromLaunch() async {
        let (sut, archive, _, time) = makeSUT()

        time.advance(by: .seconds(86_399))
        sut.applyRetentionIfDue()
        time.advance(by: .seconds(1))
        sut.applyRetentionIfDue()
        await sut.settled()
        XCTAssertEqual(archive.writes.count, 1)
        time.advance(by: .seconds(86_399))
        sut.applyRetentionIfDue()
        time.advance(by: .seconds(1))
        sut.applyRetentionIfDue()

        await sut.settled()
        XCTAssertEqual(archive.writes, [.applyRetention, .applyRetention])
    }

    func test_applyRetentionIfDue_whenItFailsReportsTheFailure() async {
        let (sut, archive, failures, time) = makeSUT()
        archive.retentionError = anyError()

        time.advance(by: .seconds(86_400))
        sut.applyRetentionIfDue()

        await sut.settled()
        XCTAssertEqual(failures.errors.count, 1)
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
    }

    func test_setRetention_setsThenAppliesItInOrderWithTheSaves() async {
        let (sut, archive, _, _) = makeSUT()
        let first = makeEvent(makeSessionStarted("s1"), timestamp: nowMs)
        let second = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)

        sut.save(first)
        sut.setRetention(Retention(days: 3))
        sut.setRetention(Retention(days: 2))
        sut.save(second)

        await sut.settled()
        XCTAssertEqual(
            archive.writes,
            [.save(first), .setRetention(Retention(days: 3)), .applyRetention, .setRetention(Retention(days: 2)), .applyRetention, .save(second)])
    }

    func test_setCaptureText_switchesTheHistoryInOrderWithTheSaves() async {
        let (sut, archive, _, _) = makeSUT()
        let first = makeEvent(makeSessionStarted("s1"), timestamp: nowMs)
        let second = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)

        sut.save(first)
        sut.setCaptureText(true)
        sut.setCaptureText(false)
        sut.save(second)

        await sut.settled()
        XCTAssertEqual(archive.writes, [.save(first), .setCaptureText(true), .setCaptureText(false), .save(second)])
    }

    func test_setCaptureText_whenItFailsReportsTheFailure() async {
        let (sut, archive, failures, _) = makeSUT()
        archive.captureError = anyError()

        sut.setCaptureText(false)

        await sut.settled()
        XCTAssertEqual(failures.errors.count, 1)
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
    }

    func test_setRetention_whenItFailsReportsTheFailure() async {
        let (sut, archive, failures, _) = makeSUT()
        archive.retentionError = anyError()

        sut.setRetention(Retention(days: 3))

        await sut.settled()
        XCTAssertEqual(failures.errors.count, 1)
        XCTAssertEqual(failures.errors.map { $0 as? AnyError }, [anyError()])
    }

    func test_deleteAll_deletesAfterTheSavesAlreadyAskedForAndForgetsTheRestoredCounts() async {
        let (sut, archive, _, _) = makeSUT()
        archive.restoreResult = .success(StoredEvents(events: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)], unreadable: 2))
        _ = await sut.restore(retention: Retention(), captureText: false)
        let before = makeEvent(makeSessionStarted("s2"), timestamp: nowMs)
        let after = makeEvent(makeSessionStarted("s3"), timestamp: nowMs)

        sut.save(before)
        sut.deleteAll()
        sut.save(after)

        XCTAssertEqual(sut.restored.events, 0)
        XCTAssertEqual(sut.restored.unreadable, 0)
        await sut.settled()
        XCTAssertEqual(archive.writes, [.setRetention(Retention()), .restore, .save(before), .deleteAll, .save(after)])
    }

    func test_stored_readsAfterTheSavesAlreadyAskedFor() async throws {
        let (sut, archive, _, _) = makeSUT()
        let saved = makeEvent(makeSessionStarted("s1"), timestamp: nowMs)
        archive.storedResult = .success([saved])

        sut.save(saved)
        let stored = try await sut.stored(since: nowMs - 60_000)

        XCTAssertEqual(stored, [saved])
        XCTAssertEqual(archive.messages, [.save(saved), .stored(since: nowMs - 60_000)])
    }

    func test_stored_deliversTheHistorysErrorWithoutReportingIt() async {
        let (sut, archive, failures, _) = makeSUT()
        archive.storedResult = .failure(anyError())

        do {
            _ = try await sut.stored(since: nowMs)
            XCTFail("Expected the history's error")
        } catch {
            XCTAssertEqual(error as? AnyError, anyError())
        }
        XCTAssertTrue(failures.errors.isEmpty)
    }

    func test_restore_overtakenByDeleteAllGivesNothing() async {
        let (sut, archive, _, _) = makeSUT()
        archive.restoreResult = .success(StoredEvents(events: [makeEvent(makeSessionStarted("s1"), timestamp: nowMs)], unreadable: 2))
        archive.holdsRestore = true
        let restoring = Task { await sut.restore(retention: Retention(), captureText: false) }
        await archive.waitUntilRestoreHeld()

        sut.deleteAll()
        archive.releaseRestore()
        let restored = await restoring.value

        XCTAssertNil(restored)
        XCTAssertEqual(sut.restored.events, 0)
        XCTAssertEqual(sut.restored.unreadable, 0)
    }

    func test_deleteAll_whenItFailsReportsTheFailure() async {
        let (sut, archive, failures, _) = makeSUT()
        archive.retentionError = anyError()

        sut.deleteAll()

        await sut.settled()
        XCTAssertEqual(failures.errors.count, 1)
    }

    // MARK: - Helpers

    /// A read comes after the work already asked for, so once it returns that work is done and its failures told.
    private let nowMs: Double = 1_800_000_000_000

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (
        sut: EventRecorder, archive: ArchiveSpy, failures: StoreFailureSpy, time: TimeSpy
    ) {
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
            case restore
            case applyRetention
            case setRetention(Retention)
            case setCaptureText(Bool)
            case deleteAll
            case stored(since: Double)
        }

        private struct State {
            var messages: [Message] = []
            var saveError: AnyError?
            var restoreResult: Result<StoredEvents, AnyError> = .success(StoredEvents(events: []))
            var retentionError: AnyError?
            var captureError: AnyError?
            var captureText = false
            var holdsRestore = false
            var storedResult: Result<[Event], AnyError> = .success([])
        }

        private let state = Mutex(State())
        private let heldRestore = SpyRecord<CheckedContinuation<Void, Never>?>(nil)
        var storagePolicy: StoragePolicy { StoragePolicy(captureText: state.withLock { $0.captureText }) }

        var messages: [Message] { state.withLock { $0.messages } }
        /// The messages other than reads.
        var writes: [Message] {
            messages.filter {
                if case .stored = $0 { false } else { true }
            }
        }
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
        var captureError: AnyError? {
            get { state.withLock { $0.captureError } }
            set { state.withLock { $0.captureError = newValue } }
        }
        var storedResult: Result<[Event], AnyError> {
            get { state.withLock { $0.storedResult } }
            set { state.withLock { $0.storedResult = newValue } }
        }
        /// Holds the next restore open until `releaseRestore()`.
        var holdsRestore: Bool {
            get { state.withLock { $0.holdsRestore } }
            set { state.withLock { $0.holdsRestore = newValue } }
        }
        func waitUntilRestoreHeld(file: StaticString = #filePath, line: UInt = #line) async {
            await heldRestore.wait(until: { $0 != nil }, "the restore held", file: file, line: line)
        }

        func releaseRestore() {
            heldRestore.update {
                $0?.resume()
                $0 = nil
            }
        }

        func save(_ event: Event) throws {
            try state.withLock {
                $0.messages.append(.save(event))
                if let error = $0.saveError { throw error }
            }
        }

        func setCaptureText(_ captureText: Bool) throws -> Int {
            try state.withLock {
                $0.messages.append(.setCaptureText(captureText))
                $0.captureText = captureText
                if let error = $0.captureError { throw error }
                return 0
            }
        }

        func stored(since timestamp: Double) throws -> [Event] {
            try state.withLock {
                $0.messages.append(.stored(since: timestamp))
                return try $0.storedResult.get()
            }
        }

        func restore() async throws -> StoredEvents {
            let holds = state.withLock {
                $0.messages.append(.restore)
                defer { $0.holdsRestore = false }
                return $0.holdsRestore
            }
            if holds {
                await withCheckedContinuation { continuation in heldRestore.update { $0 = continuation } }
            }
            return try state.withLock { try $0.restoreResult.get() }
        }

        func setRetention(_ retention: Retention) {
            state.withLock { $0.messages.append(.setRetention(retention)) }
        }

        func deleteAll() throws {
            try state.withLock {
                $0.messages.append(.deleteAll)
                if let error = $0.retentionError { throw error }
            }
        }

        func applyRetention() throws {
            try state.withLock {
                $0.messages.append(.applyRetention)
                if let error = $0.retentionError { throw error }
            }
        }
    }
}
