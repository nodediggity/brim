import BrimCore
import Foundation
import XCTest

@MainActor
final class InspectorPresenterTests: XCTestCase {
    func test_present_withoutASessionSaysHowToInspectOne() {
        let (sut, window) = makeSUT()

        sut.present(state(nil))

        XCTAssertEqual(
            window.displayed,
            [
                .empty(
                    InspectorPlaceholderViewModel(
                        windowTitle: "Inspector", title: "No session", text: "Pick a session in Brim's menu, then choose Open Inspector."))
            ])
    }

    func test_present_showsTheInspectedSessionByItsNameInItsView() {
        let (sut, window) = makeSUT()
        let session = session(tokens: 1_277)

        sut.present(state(InspectedSession(session: session, view: .timing, name: "Trip planner")))

        let header = InspectorHeaderPresenter.map(
            session: session, number: 3, name: "Trip planner", simulators: [], host: host, budget: .default, locale: locale, calendar: calendar)
        XCTAssertTrue(header.title.hasSuffix("— Trip planner"), header.title)
        XCTAssertEqual(
            window.displayed,
            [
                .session(
                    InspectorPaneViewModel(
                        header: header, view: .timing,
                        content: InspectorContentPresenter.map(session: session, view: .timing, captureText: false, budget: .default, locale: locale),
                        canCompare: false))
            ])
    }

    func test_present_showsTheCapturedTextAsTheInspectedSessionsSettingSays() {
        let (sut, window) = makeSUT()

        sut.present(state(InspectedSession(session: session(tokens: 1_277), view: .tokens, captureText: true)))

        guard case .session(let pane) = window.displayed.last else {
            return XCTFail("Expected the session, got \(String(describing: window.displayed.last))")
        }
        guard case .on = pane.content.capturedText else { return XCTFail("Expected capture on, got \(pane.content.capturedText)") }
    }

    func test_present_offersCompareWithTwoRunsToCompare() {
        let (sut, window) = makeSUT()

        sut.present(state(InspectedSession(session: session(tokens: 1_277), view: .tokens), canCompare: true))

        guard case .session(let pane) = window.displayed.last else {
            return XCTFail("Expected the session, got \(String(describing: window.displayed.last))")
        }
        XCTAssertTrue(pane.canCompare)
    }

    func test_present_showsNothingAgainWhenNothingChanged() {
        let (sut, window) = makeSUT()

        XCTAssertTrue(sut.present(state(InspectedSession(session: session(tokens: 1_277), view: .tokens))))
        XCTAssertFalse(sut.present(state(InspectedSession(session: session(tokens: 1_277), view: .tokens))))

        XCTAssertEqual(window.displayed.count, 1)
    }

    func test_present_showsTheWindowAgainAsTheSessionOrViewChanges() {
        let (sut, window) = makeSUT()
        sut.present(state(InspectedSession(session: session(tokens: 1_277), view: .tokens)))

        sut.present(state(InspectedSession(session: session(tokens: 1_277, 1_520), view: .tokens)))
        sut.present(state(InspectedSession(session: session(tokens: 1_277, 1_520), view: .timing)))
        sut.present(state(nil))

        XCTAssertEqual(window.displayed.count, 4)
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_GB")
    private let host = HostModel(majorVersion: 27, minorVersion: 1, availability: .available)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (InspectorPresenter, WindowViewSpy) {
        let window = WindowViewSpy()
        let sut = InspectorPresenter(window: window, host: { [host] in host }, locale: locale, calendar: calendar)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(window, file: file, line: line)
        return (sut, window)
    }

    private func state(_ inspected: InspectedSession?, canCompare: Bool = false) -> InspectorState {
        InspectorState(inspected: inspected, numbers: [session(tokens: 1).key: 3], simulators: [], budget: .default, canCompare: canCompare)
    }

    private func session(tokens totals: Int...) -> Session {
        makeMeasuredSession(
            tokens: totals.last, exactness: .exact,
            requests: makeCompletedRequests(
                totals.map {
                    Event.TokenUsage(input: $0 - 100, output: 100, total: $0, exactness: .exact)
                }))
    }

    private final class WindowViewSpy: InspectorWindowView {
        private(set) var displayed: [InspectorWindowViewModel] = []

        func display(_ viewModel: InspectorWindowViewModel) {
            displayed.append(viewModel)
        }
    }
}
