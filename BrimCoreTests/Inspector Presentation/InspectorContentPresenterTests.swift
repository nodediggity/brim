import BrimCore
import Foundation
import XCTest

final class InspectorContentPresenterTests: XCTestCase {
    func test_map_tokensDrawsTheContextChartAboveTheCards() {
        let session = session()

        let content = InspectorContentPresenter.map(session: session, view: .tokens, budget: .default, locale: locale)

        XCTAssertEqual(content.chart, .tokens(ContextChartPresenter.map(session: session, budget: .default, locale: locale)))
        XCTAssertEqual(content.conversation, ConversationPresenter.map(session: session, budget: .default, locale: locale))
        XCTAssertEqual(content.timing, TimingPresenter.table(session: session, locale: locale))
    }

    func test_map_timingDrawsTheTimingChartAboveTheSameCards() {
        let session = session()

        let content = InspectorContentPresenter.map(session: session, view: .timing, budget: .default, locale: locale)

        XCTAssertEqual(content.chart, .timing(TimingPresenter.chart(session: session, locale: locale)))
        XCTAssertEqual(content.conversation, ConversationPresenter.map(session: session, budget: .default, locale: locale))
        XCTAssertEqual(content.timing, TimingPresenter.table(session: session, locale: locale))
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_GB")

    private func session() -> Session {
        makeMeasuredSession(tokens: 1_290, exactness: .exact, requests: makeCompletedRequests([
            Event.TokenUsage(input: 1_121, output: 156, total: 1_277, exactness: .exact),
        ]))
    }
}
