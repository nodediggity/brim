import BrimCore
import Synchronization
import XCTest

final class LogPredicateCheckerTests: XCTestCase {
    func test_check_runsLogShowOnTheFirstBootedSimulatorInListingOrder() async throws {
        let runs = Mutex<[[String]]>([])
        let sut = makeSUT(devices: [
            makeDevice(udid: "C", state: "Booted"), makeDevice(udid: "A", state: "Shutdown"), makeDevice(udid: "B", state: "Booted"),
        ]) { arguments in runs.withLock { $0.append(arguments) } }

        let outcome = try await sut.check(" category == \"x\" ")

        XCTAssertEqual(outcome, .accepted)
        XCTAssertEqual(runs.withLock { $0 }, [LogStreamCommand.checkArguments(udid: "B", predicate: "category == \"x\"")])
    }

    func test_check_acceptsNoPredicateOrTheDefaultWithoutRunningAnything() async throws {
        let sut = LogPredicateChecker(
            devices: {
                XCTFail("listed simulators")
                return []
            }, run: { _ in XCTFail("ran a check") })

        for text in ["", "  ", LogStreamCommand.defaultPredicate] {
            let outcome = try await sut.check(text)
            XCTAssertEqual(outcome, .accepted, text)
        }
    }

    func test_check_rejectsAPredicateLogShowExitsNonZeroFor() async throws {
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Booted")]) { _ in
            throw ProcessRunner.NonZeroExit(
                command: ["simctl"], status: 64, endedBySignal: false, standardError: "log: Invalid predicate: nonsense\n")
        }

        let outcome = try await sut.check("nonsense")

        XCTAssertEqual(outcome, .rejected(reason: "log: Invalid predicate: nonsense"))
    }

    func test_check_isNotCheckedWhenLogShowEndsBySignal() async throws {
        let killed = ProcessRunner.NonZeroExit(command: ["simctl"], status: 9, endedBySignal: true, standardError: "log: Invalid predicate")
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Booted")]) { _ in throw killed }

        let outcome = try await sut.check("category == \"x\"")

        XCTAssertEqual(outcome, .notChecked(reason: killed.localizedDescription))
    }

    func test_check_needsABootedSimulator() async throws {
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Shutdown")]) { _ in XCTFail("ran a check") }

        let outcome = try await sut.check("category == \"x\"")

        XCTAssertEqual(outcome, .noSimulatorBooted)
    }

    func test_check_isNotCheckedWhenTheSimulatorsCannotBeListed() async throws {
        let sut = LogPredicateChecker(
            devices: { throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "simctl hung"]) },
            run: { _ in XCTFail("ran a check") })

        let outcome = try await sut.check("category == \"x\"")

        XCTAssertEqual(outcome, .notChecked(reason: "simctl hung"))
    }

    func test_check_isNotCheckedWhenLogShowFailsOtherwise() async throws {
        let timedOut = ProcessRunner.TimedOut(command: ["simctl"], timeout: .seconds(10))
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Booted")]) { _ in throw timedOut }

        let outcome = try await sut.check("category == \"x\"")

        XCTAssertEqual(outcome, .notChecked(reason: timedOut.localizedDescription))
    }

    func test_check_endsWithCancellationWhenCancelled() async {
        let started = expectation(description: "log show started")
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Booted")]) { _ in
            started.fulfill()
            await suspendUntilCancelled()
            throw CancellationError()
        }

        await assertCancelled(sut, onceStarted: started)
    }

    func test_check_endsWithCancellationWhenCancellingEndsLogShow() async {
        let started = expectation(description: "log show started")
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Booted")]) { _ in
            started.fulfill()
            await suspendUntilCancelled()
            throw ProcessRunner.NonZeroExit(command: ["simctl"], status: 15, endedBySignal: true, standardError: "")
        }

        await assertCancelled(sut, onceStarted: started)
    }

    // MARK: - Helpers

    private func assertCancelled(
        _ sut: LogPredicateChecker, onceStarted started: XCTestExpectation, file: StaticString = #filePath, line: UInt = #line
    ) async {
        let check = Task { try await sut.check("category == \"x\"") }
        await fulfillment(of: [started], timeout: 5)

        check.cancel()

        do {
            let outcome = try await check.value
            XCTFail("gave \(outcome)", file: file, line: line)
        } catch {
            XCTAssertTrue(error is CancellationError, "threw \(error)", file: file, line: line)
        }
    }

    private func makeSUT(devices: [SimulatorDevice], run: @escaping @Sendable ([String]) async throws -> Void) -> LogPredicateChecker {
        LogPredicateChecker(devices: { devices }, run: run)
    }
}
