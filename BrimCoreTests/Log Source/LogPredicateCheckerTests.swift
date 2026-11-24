import XCTest
import BrimCore
import Synchronization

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
        let sut = makeSUT(devices: { XCTFail("listed simulators"); return [] }, run: { _ in XCTFail("ran a check") })

        for text in ["", "  ", LogStreamCommand.defaultPredicate] {
            let outcome = try await sut.check(text)
            XCTAssertEqual(outcome, .accepted, text)
        }
    }

    func test_check_rejectsAPredicateLogShowExitsNonZeroFor() async throws {
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Booted")]) { arguments in
            throw ProcessRunner.NonZeroExit(command: arguments, status: 64, endedBySignal: false, standardError: "log: Invalid predicate: nonsense\n")
        }

        let outcome = try await sut.check("nonsense")

        XCTAssertEqual(outcome, .rejected(reason: "log: Invalid predicate: nonsense"))
    }

    func test_check_needsABootedSimulator() async throws {
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Shutdown")]) { _ in XCTFail("ran a check") }

        let outcome = try await sut.check("category == \"x\"")

        XCTAssertEqual(outcome, .noSimulatorBooted)
    }

    func test_check_isNotCheckedWhenTheSimulatorsCannotBeListed() async throws {
        let sut = makeSUT(devices: { throw NSError(domain: "test", code: 1, userInfo: [NSLocalizedDescriptionKey: "simctl hung"]) }, run: { _ in XCTFail("ran a check") })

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
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Booted")]) { _ in try await Task.sleep(for: .seconds(60)) }

        await assertCancelled(sut)
    }

    func test_check_endsWithCancellationWhenCancellingEndsLogShow() async {
        let sut = makeSUT(devices: [makeDevice(udid: "A", state: "Booted")]) { arguments in
            try? await Task.sleep(for: .seconds(60))
            throw ProcessRunner.NonZeroExit(command: arguments, status: 15, endedBySignal: true, standardError: "")
        }

        await assertCancelled(sut)
    }

    // MARK: - Helpers

    private func assertCancelled(_ sut: LogPredicateChecker, file: StaticString = #filePath, line: UInt = #line) async {
        let check = Task { try await sut.check("category == \"x\"") }
        check.cancel()
        do {
            let outcome = try await check.value
            XCTFail("gave \(outcome)", file: file, line: line)
        } catch {
            XCTAssertTrue(error is CancellationError, "threw \(error)", file: file, line: line)
        }
    }

    private func makeSUT(devices: [SimulatorDevice], run: @escaping @Sendable ([String]) async throws -> Void) -> LogPredicateChecker {
        makeSUT(devices: { devices }, run: run)
    }

    private func makeSUT(
        devices: @escaping @Sendable () async throws -> [SimulatorDevice], run: @escaping @Sendable ([String]) async throws -> Void
    ) -> LogPredicateChecker {
        LogPredicateChecker(devices: devices, run: run)
    }
}
