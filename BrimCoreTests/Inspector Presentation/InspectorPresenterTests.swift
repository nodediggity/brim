import BrimCore
import Foundation
import XCTest

@MainActor
final class InspectorPresenterTests: XCTestCase {
    func test_present_showsTheSessionInTheView() {
        let (sut, view) = makeSUT()
        let session = session(tokens: 1_277)

        sut.present(session, view: .timing, budget: .default)

        XCTAssertEqual(view.displayed, [InspectorContentPresenter.map(session: session, view: .timing, budget: .default, locale: locale)])
    }

    func test_present_showsNothingAgainWhenNothingChanged() {
        let (sut, view) = makeSUT()

        XCTAssertTrue(sut.present(session(tokens: 1_277), view: .tokens, budget: .default))
        XCTAssertFalse(sut.present(session(tokens: 1_277), view: .tokens, budget: .default))

        XCTAssertEqual(view.displayed.count, 1)
    }

    func test_present_showsTheContentAgainAsTheSessionChanges() {
        let (sut, view) = makeSUT()
        sut.present(session(tokens: 1_277), view: .tokens, budget: .default)

        XCTAssertTrue(sut.present(session(tokens: 1_277, 1_520), view: .tokens, budget: .default))

        XCTAssertEqual(view.displayed.count, 2)
    }

    func test_present_showsTheContentAgainForAnotherViewOrBudget() throws {
        let (sut, view) = makeSUT()
        let session = session(tokens: 1_277)
        sut.present(session, view: .tokens, budget: .default)

        sut.present(session, view: .timing, budget: .default)
        sut.present(session, view: .tokens, budget: try XCTUnwrap(ContextBudget(warning: 0.1, critical: 0.2)))

        XCTAssertEqual(view.displayed.count, 3)
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_GB")

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> (InspectorPresenter, ContentViewSpy) {
        let view = ContentViewSpy()
        let sut = InspectorPresenter(content: view, locale: locale)
        trackForMemoryLeaks(sut, file: file, line: line)
        trackForMemoryLeaks(view, file: file, line: line)
        return (sut, view)
    }

    private func session(tokens totals: Int...) -> Session {
        makeMeasuredSession(tokens: totals.last, exactness: .exact, requests: makeCompletedRequests(totals.map {
            Event.TokenUsage(input: $0 - 100, output: 100, total: $0, exactness: .exact)
        }))
    }

    private final class ContentViewSpy: InspectorContentView {
        private(set) var displayed: [InspectorContentViewModel] = []

        func display(_ viewModel: InspectorContentViewModel) {
            displayed.append(viewModel)
        }
    }
}
