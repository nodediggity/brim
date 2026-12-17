import BrimCore
import Foundation
import XCTest

final class InspectorContentPresenterTests: XCTestCase {
    func test_map_tokensDrawsTheContextChartAboveTheCards() {
        let session = session()

        let content = InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale)

        XCTAssertEqual(content.session, session.key)
        XCTAssertEqual(content.chart, .tokens(ContextChartPresenter.map(session: session, budget: .default, locale: locale)))
        XCTAssertEqual(content.conversation, ConversationPresenter.map(session: session, budget: .default, locale: locale))
        XCTAssertEqual(content.timing, TimingPresenter.table(session: session, locale: locale))
    }

    func test_map_timingDrawsTheTimingChartAboveTheSameCards() {
        let session = session()

        let content = InspectorContentPresenter.map(session: session, view: .timing, captureText: false, budget: .default, locale: locale)

        XCTAssertEqual(content.chart, .timing(TimingPresenter.chart(session: session, locale: locale)))
        XCTAssertEqual(content.conversation, ConversationPresenter.map(session: session, budget: .default, locale: locale))
        XCTAssertEqual(content.timing, TimingPresenter.table(session: session, locale: locale))
    }

    func test_map_putsTheCapturedTextPanelUnderTheCardsAsTheSettingSays() {
        let session = session()

        let off = InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale)
        let on = InspectorContentPresenter.map(session: session, view: .timing, captureText: true, budget: .default, locale: locale)

        XCTAssertEqual(off.capturedText, CapturedTextPresenter.map(session: session, captureText: false, locale: locale))
        XCTAssertEqual(on.capturedText, CapturedTextPresenter.map(session: session, captureText: true, locale: locale))
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_GB")

    private func session() -> Session {
        makeMeasuredSession(
            tokens: 1_290, exactness: .exact,
            requests: makeCompletedRequests([
                Event.TokenUsage(input: 1_121, output: 156, total: 1_277, exactness: .exact)
            ]))
    }
}
