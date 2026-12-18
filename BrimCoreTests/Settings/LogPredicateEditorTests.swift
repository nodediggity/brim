import BrimCore
import XCTest

@MainActor
final class LogPredicateEditorTests: XCTestCase {
    func test_apply_appliesAPredicateTheCheckAccepts() async {
        let (sut, check, applied, changes) = makeSUT()
        check.outcome = .accepted

        await sut.apply("subsystem == \"x\"")

        XCTAssertEqual(check.checked, ["subsystem == \"x\""])
        XCTAssertEqual(applied.values, ["subsystem == \"x\""])
        XCTAssertNil(sut.problem)
        XCTAssertFalse(sut.isChecking)
        XCTAssertEqual(changes.count, 2)
    }

    func test_apply_keepsWhatTheCheckFoundAndAppliesNothing() async {
        let outcomes: [(LogPredicateChecker.Outcome, LogPredicateEditor.Problem)] = [
            (.rejected(reason: "Bad predicate"), .rejected(reason: "Bad predicate")),
            (.noSimulatorBooted, .noSimulatorBooted),
            (.notChecked(reason: "Timed out"), .notChecked(reason: "Timed out")),
        ]

        for (outcome, problem) in outcomes {
            let (sut, check, applied, _) = makeSUT()
            check.outcome = outcome

            await sut.apply("subsystem == \"x\"")

            XCTAssertEqual(sut.problem, problem)
            XCTAssertEqual(applied.values, [])
        }
    }

    func test_apply_isCheckingUntilTheCheckEnds() async {
        let (sut, check, _, _) = makeSUT()
        check.onCheck = { [weak sut] in XCTAssertEqual(sut?.isChecking, true) }

        await sut.apply("subsystem == \"x\"")

        XCTAssertFalse(sut.isChecking)
    }

    func test_apply_clearsAnEarlierProblemOnceAccepted() async {
        let (sut, check, _, _) = makeSUT()
        check.outcome = .rejected(reason: "Bad predicate")
        await sut.apply("bad")

        check.outcome = .accepted
        await sut.apply("subsystem == \"x\"")

        XCTAssertNil(sut.problem)
    }

    func test_apply_whileCheckingDoesNothing() async {
        let (sut, check, applied, _) = makeSUT()
        check.holds = true
        let first = Task.immediate { await sut.apply("first") }
        XCTAssertEqual(check.checked, ["first"], "Expected the check started at once")

        await sut.apply("second")
        check.release()
        await first.value

        XCTAssertEqual(check.checked, ["first"])
        XCTAssertEqual(applied.values, ["first"])
    }

    func test_useDefault_whileCheckingWinsOverTheCheckWhenItEnds() async {
        let (sut, check, applied, _) = makeSUT()
        check.holds = true
        let checking = Task.immediate { await sut.apply("subsystem == \"x\"") }
        XCTAssertEqual(check.checked.count, 1, "Expected the check started at once")

        sut.useDefault()
        check.release()
        await checking.value

        XCTAssertEqual(applied.values, [nil])
        XCTAssertNil(sut.problem)
        XCTAssertFalse(sut.isChecking)
    }

    func test_useDefault_appliesNoPredicateWithoutACheckAndClearsTheProblem() async {
        let (sut, check, applied, _) = makeSUT()
        check.outcome = .rejected(reason: "Bad predicate")
        await sut.apply("bad")

        sut.useDefault()

        XCTAssertEqual(check.checked, ["bad"])
        XCTAssertEqual(applied.values, [nil])
        XCTAssertNil(sut.problem)
    }

    // MARK: - Helpers

    @MainActor
    private final class CheckStub {
        var outcome = LogPredicateChecker.Outcome.accepted
        var onCheck: () -> Void = {}
        /// Holds only the next check open.
        var holds = false
        private(set) var checked: [String] = []
        private var held: CheckedContinuation<Void, Never>?

        func check(_ text: String) async -> LogPredicateChecker.Outcome {
            checked.append(text)
            onCheck()
            if holds {
                holds = false
                await withCheckedContinuation { held = $0 }
            }
            return outcome
        }

        func release() {
            held?.resume()
            held = nil
        }
    }

    @MainActor
    private final class Recorder<Value> {
        var values: [Value] = []
        var count: Int { values.count }
    }

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line)
        -> (LogPredicateEditor, CheckStub, Recorder<String?>, Recorder<Void>)
    {
        let check = CheckStub()
        let applied = Recorder<String?>()
        let changes = Recorder<Void>()
        let sut = LogPredicateEditor(
            check: { await check.check($0) }, apply: { applied.values.append($0) }, changed: { changes.values.append(()) })
        trackForMemoryLeaks(sut, file: file, line: line)
        return (sut, check, applied, changes)
    }
}
