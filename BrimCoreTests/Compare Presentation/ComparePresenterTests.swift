import BrimCore
import Foundation
import XCTest

@MainActor
final class ComparePresenterTests: XCTestCase {
    func test_content_wordsThePickersAndComparesTwoDifferentRuns() {
        let (a, b) = (run("s1", tripPlanner), run("s2", runB))
        let compared = ComparedRuns(runs: [b, a], a: a, b: b, names: [a.key: "Trip planner"])

        let content = CompareContentPresenter.map(compared, numbers: numbers, simulators: [], budget: .default, locale: locale, calendar: calendar)

        XCTAssertEqual(
            content.pickers,
            ComparePickersPresenter.map(
                runs: [b, a], a: a, b: b, numbers: numbers, names: [a.key: "Trip planner"], simulators: [], locale: locale, calendar: calendar))
        XCTAssertEqual(content.comparison, ComparisonPresenter.map(SessionComparison(a: a, b: b, budget: .default), budget: .default, locale: locale))
    }

    func test_content_comparesNothingWithoutTwoDifferentRuns() {
        let run = run("s1", tripPlanner)

        XCTAssertNil(content(ComparedRuns(runs: [run], a: run, b: run, names: [:])).comparison)
        XCTAssertNil(content(ComparedRuns(runs: [run], a: nil, b: run, names: [:])).comparison)
        XCTAssertNil(content(ComparedRuns(runs: [run], a: run, b: nil, names: [:])).comparison)
    }

    func test_present_showsTheWindowsTitleAndContent() {
        let (sut, window) = makeSUT()
        let state = state(a: run("s1", tripPlanner), b: run("s2", runB))

        sut.present(state)

        XCTAssertEqual(window.displayed, [CompareWindowViewModel(windowTitle: "Compare Runs", content: content(state.compared))])
    }

    func test_present_showsTheWindowAgainOnlyWhenItChanges() {
        let (sut, window) = makeSUT()
        let (a, b) = (run("s1", tripPlanner), run("s2", runB))

        sut.present(state(a: a, b: b))
        sut.present(state(a: a, b: b))
        XCTAssertEqual(window.displayed.count, 1)

        sut.present(state(a: b, b: a))
        XCTAssertEqual(window.displayed.count, 2)
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_GB")
    private let runB = [exact(1121, 156), exact(1014, 171), exact(1269, 188), exact(1531, 214), exact(2135, 142)]

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private var numbers: [Session.Key: Int] {
        [run("s1", []).key: 1, run("s2", []).key: 2]
    }

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (ComparePresenter, WindowViewSpy) {
        let window = WindowViewSpy()
        let sut = ComparePresenter(window: window, locale: locale, calendar: calendar)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(window, file: file, line: line)
        return (sut, window)
    }

    private func content(_ compared: ComparedRuns) -> CompareContentViewModel {
        CompareContentPresenter.map(compared, numbers: numbers, simulators: [], budget: .default, locale: locale, calendar: calendar)
    }

    private func state(a: Session, b: Session) -> CompareState {
        CompareState(compared: ComparedRuns(runs: [b, a], a: a, b: b, names: [:]), numbers: numbers, simulators: [], budget: .default)
    }

    private func run(_ id: SessionID, _ usages: [Event.TokenUsage?]) -> Session {
        makeMeasuredSession(Session.Key(pid: 100, session: id), process: "Planner", tokens: nil, requests: makeCompletedRequests(usages))
    }

    private final class WindowViewSpy: CompareWindowView {
        private(set) var displayed: [CompareWindowViewModel] = []

        func display(_ viewModel: CompareWindowViewModel) {
            displayed.append(viewModel)
        }
    }
}
