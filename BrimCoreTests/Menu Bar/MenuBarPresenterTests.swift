import BrimCore
import XCTest

@MainActor
final class MenuBarPresenterTests: XCTestCase {
    func test_present_displaysTheGlyphForTheSessionsAndPause() {
        let (sut, view) = makeSUT()

        sut.present(sessions: [makeMeasuredSession(tokens: 1_000)], budget: .default, isPaused: false, sourceHealth: [:])
        sut.present(sessions: [], budget: .default, isPaused: true, sourceHealth: [:])

        XCTAssertEqual(view.glyphs.map(\.style), [.ok, .paused])
        XCTAssertEqual(view.glyphs.first?.rows.map(\.level), [.ok])
    }

    func test_present_measuresAgainstTheGivenBudget() throws {
        let (sut, view) = makeSUT()
        let budget = try XCTUnwrap(ContextBudget(warning: 0.1, critical: 0.2))

        sut.present(sessions: [makeMeasuredSession(tokens: 1_000)], budget: budget, isPaused: false, sourceHealth: [:])

        XCTAssertEqual(view.glyphs.map(\.style), [.critical])
    }

    func test_present_displaysAgainWhenANewBudgetChangesALevel() throws {
        let (sut, view) = makeSUT()
        let session = makeMeasuredSession(tokens: 1_000)

        sut.present(sessions: [session], budget: .default, isPaused: false, sourceHealth: [:])
        sut.present(sessions: [session], budget: try XCTUnwrap(ContextBudget(warning: 0.6, critical: 0.9)), isPaused: false, sourceHealth: [:])
        sut.present(sessions: [session], budget: try XCTUnwrap(ContextBudget(warning: 0.1, critical: 0.9)), isPaused: false, sourceHealth: [:])

        XCTAssertEqual(view.glyphs.map(\.style), [.ok, .warning])
    }

    func test_present_displaysOnlyWhenTheGlyphChanges() {
        let (sut, view) = makeSUT()
        let session = makeMeasuredSession(tokens: 1_000)

        sut.present(sessions: [session], budget: .default, isPaused: false, sourceHealth: [:])
        sut.present(sessions: [session], budget: .default, isPaused: false, sourceHealth: [.log: .running])

        XCTAssertEqual(view.glyphs.count, 1)
    }

    func test_present_displaysAgainWhenAnythingTheGlyphShowsChanges() {
        let (sut, view) = makeSUT()
        let notes = makeMeasuredSession(process: "Notes", tokens: 1_000)
        let changes: [(String, [Session], Bool, [Event.SourceKind: SourceHealth])] = [
            ("first", [notes], false, [:]),
            ("fill", [makeMeasuredSession(process: "Notes", tokens: 1_001)], false, [:]),
            ("app", [makeMeasuredSession(process: "Maps", tokens: 1_001)], false, [:]),
            ("source problem", [makeMeasuredSession(process: "Maps", tokens: 1_001)], false, [.log: .reconnecting(attempt: 1)]),
            ("pause", [makeMeasuredSession(process: "Maps", tokens: 1_001)], true, [.log: .reconnecting(attempt: 1)]),
        ]

        for (index, (name, sessions, isPaused, health)) in changes.enumerated() {
            sut.present(sessions: sessions, budget: .default, isPaused: isPaused, sourceHealth: health)
            XCTAssertEqual(view.glyphs.count, index + 1, "Expected the \(name) shown")
        }
    }

    func test_present_marksASourceProblemFromAnySource() {
        let problems: [SourceHealth] = [
            .reconnecting(attempt: 1), .degraded(.undecodableLines(count: 1, firstLine: 3)), .failed(.unreadableFile(name: "f", reason: "r")),
        ]
        for kind in [Event.SourceKind.probe, .log, .trace] {
            for problem in problems {
                let (sut, view) = makeSUT()

                sut.present(sessions: [], budget: .default, isPaused: false, sourceHealth: [kind: problem])

                XCTAssertEqual(view.glyphs.map(\.sourceProblem), [true], "For \(kind), \(problem)")
            }
        }
    }

    func test_present_marksNoProblemWhileEverySourceIsWell() {
        let (sut, view) = makeSUT()

        sut.present(sessions: [], budget: .default, isPaused: false, sourceHealth: [.probe: .idle, .log: .running, .trace: .finished])

        XCTAssertEqual(view.glyphs.map(\.sourceProblem), [false])
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (sut: MenuBarPresenter, view: MenuBarGlyphViewSpy) {
        let view = MenuBarGlyphViewSpy()
        let sut = MenuBarPresenter(view: view)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(view, file: file, line: line)
        return (sut, view)
    }
}
