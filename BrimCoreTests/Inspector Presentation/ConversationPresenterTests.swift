import BrimCore
import Foundation
import XCTest

final class ConversationPresenterTests: XCTestCase {
    func test_card_isTitledWithItsKeyToTheMarks() {
        let card = map(tripPlanner)

        XCTAssertEqual(card.title, "Conversation, in order")
        XCTAssertEqual(
            card.key,
            [
                .init(exactness: .exact, title: "Exact"), .init(exactness: .counted, title: "Counted"),
                .init(exactness: .estimated, title: "Estimate"),
            ])
        XCTAssertEqual(card.longTag, "long")
    }

    func test_rows_followTheSetupThenEachTurnAsInTheTripPlanner() {
        let card = map(tripPlanner, instructions: 412, toolDefinitions: 286, outputFormat: 341, toolCount: 1, setupMeasured: true)

        XCTAssertEqual(
            card.rows.map(\.title),
            [
                "Instructions", "Tool description", "Output format", "Prompt 1 · Response 1", "Prompt 2 · Response 2",
                "Prompt 3 · Response 3", "Prompt 4 · Response 4", "Prompt 5", "Response 5",
            ])
        XCTAssertEqual(card.rows.map(\.value), ["412", "286", "341", "82 · 156", "78 · 171", "84 · 188", "74 · 214", "390", "142"])
        XCTAssertEqual(
            card.rows.map(\.swatch),
            [
                .part(.instructions), .part(.toolDefinitions), .part(.outputFormat), .part(.earlierTurns), .part(.earlierTurns),
                .part(.earlierTurns), .part(.earlierTurns), .part(.earlierTurns), .part(.latestResponse),
            ])
        XCTAssertEqual(card.rows.map(\.mark), [mark(.counted), mark(.counted), mark(.counted)] + Array(repeating: mark(.exact), count: 6))
        XCTAssertEqual(card.rows.map(\.isLong), [false, false, false, false, false, false, false, true, false])
        XCTAssertNil(card.caption)
    }

    func test_toolDescriptions_countTheTools() {
        XCTAssertEqual(map(tripPlanner, toolDefinitions: 286, toolCount: 3).rows.first?.title, "Tool descriptions (3)")
        XCTAssertEqual(map(tripPlanner, toolDefinitions: 286).rows.first?.title, "Tool descriptions (0)")
    }

    func test_firstPrompt_carriesTheSetupUntilItIsMeasured() {
        let card = map([exact(1121, 156), exact(1355, 171)])

        XCTAssertEqual(card.rows.map(\.title), ["Setup + prompt 1 · Response 1", "Prompt 2", "Response 2"])
        XCTAssertEqual(card.rows.map(\.value), ["1,121 · 156", "78", "171"])
        XCTAssertEqual(
            card.caption,
            "Prompts include the framework's per-turn overhead. The first also carries the session's setup (instructions, tools, output format) until the probe has measured it."
        )
    }

    func test_requestThatRanOutOfContext_isRedWithTheCountItNeeded() {
        let card = map(Array(tripPlanner.prefix(3)) + [nil], overflow: overflow(at: 45))

        XCTAssertEqual(card.rows.map(\.title).suffix(2), ["Prompt 3 · Response 3", "Request 4 ran out of context"])
        XCTAssertEqual(
            card.rows.last,
            ConversationViewModel.Row(
                swatch: .warning, title: "Request 4 ran out of context", value: "needed 4,308", isFailure: true, mark: nil,
                accessibilityLabel: "Request 4 ran out of context, needed 4,308 tokens"))
    }

    func test_requestThatFailed_isRedAndSaysSo() {
        let card = map([exact(1121, 156), nil], failed: [2])

        XCTAssertEqual(
            card.rows.last,
            ConversationViewModel.Row(
                swatch: .warning, title: "Request 2 failed", value: "—", isFailure: true, mark: nil, accessibilityLabel: "Request 2 failed"))
    }

    func test_requestThatRanOutOfContext_withoutACountHasNoValue() {
        let card = map([exact(1121, 156), nil], overflow: Session.Overflow(tokenCount: nil, contextSize: 4096, timestamp: 25))

        XCTAssertEqual(card.rows.last?.value, "—")
        XCTAssertEqual(card.rows.last?.accessibilityLabel, "Request 2 ran out of context")
    }

    func test_requestsWithoutCounts_arePlainTurns() {
        let card = map([nil, nil])

        XCTAssertEqual(
            card.rows,
            [
                ConversationViewModel.Row(
                    swatch: .part(.earlierTurns), title: "Request 1", value: "—", mark: mark(nil), accessibilityLabel: "Request 1, no token counts"),
                ConversationViewModel.Row(
                    swatch: .part(.earlierTurns), title: "Request 2", value: "—", mark: mark(nil), accessibilityLabel: "Request 2, no token counts"),
            ])
    }

    func test_rows_areSpokenWithTheirExactnessAndTheLongTag() {
        let card = map(tripPlanner, instructions: 412, setupMeasured: true)

        XCTAssertEqual(card.rows.first?.accessibilityLabel, "Instructions, 412 tokens, counted")
        XCTAssertEqual(
            card.rows.dropFirst().first?.accessibilityLabel, "Prompt 1 · Response 1, 709 · 156 tokens, exact, long", "only the instructions taken out"
        )
        XCTAssertEqual(card.rows.suffix(2).map(\.accessibilityLabel), ["Prompt 5, 390 tokens, exact, long", "Response 5, 142 tokens, exact"])
    }

    func test_total_isTheContextUsedWithItsExactness() {
        let card = map(tripPlanner, tokens: 2618, exactness: .exact)

        XCTAssertEqual(
            card.total,
            ConversationViewModel.Total(
                title: "Context used", value: "2,618", tokens: 2618, mark: mark(.exact), accessibilityLabel: "Context used, 2,618 tokens, exact"))
    }

    func test_total_ofAnUnmeasuredSessionIsUnknown() {
        let card = map([])

        XCTAssertEqual(card.total.value, "—")
        XCTAssertNil(card.total.tokens)
        XCTAssertEqual(card.total.mark, mark(nil))
        XCTAssertEqual(card.total.accessibilityLabel, "Context used, unknown")
    }

    func test_numbers_areFormattedForTheLocale() {
        let card = map([exact(1121, 156), exact(1355, 171)], tokens: 2618, locale: Locale(identifier: "de_DE"))

        XCTAssertEqual(card.rows.first?.value, "1.121 · 156")
        XCTAssertEqual(card.total.value, "2.618")
    }

    // MARK: - Helpers

    private func map(
        _ usages: [Event.TokenUsage?], tokens: Int? = nil, exactness: Event.Exactness = .exact, instructions: Int? = nil,
        toolDefinitions: Int? = nil, outputFormat: Int? = nil, toolCount: Int? = nil, setupMeasured: Bool = false,
        overflow: Session.Overflow? = nil, failed: [Int] = [], locale: Locale = Locale(identifier: "en_GB")
    ) -> ConversationViewModel {
        let requests = makeCompletedRequests(usages).enumerated().map { index, request in
            var request = request
            request.failed = failed.contains(index + 1)
            return request
        }
        let session = makeMeasuredSession(
            tokens: tokens, exactness: exactness, overflow: overflow, requests: requests, instructions: instructions,
            toolDefinitions: toolDefinitions, outputFormat: outputFormat, toolCount: toolCount, setupMeasured: setupMeasured)
        return ConversationPresenter.map(session: session, budget: .default, locale: locale)
    }

    private func mark(_ exactness: Event.Exactness?) -> ExactnessBadgeViewModel {
        switch exactness {
        case .exact:
            ExactnessBadgeViewModel(
                exactness: .exact, text: "EXACT", toolTip: "Reported by the Foundation Models framework.", accessibilityLabel: "Exactness: exact")
        case .counted:
            ExactnessBadgeViewModel(
                exactness: .counted, text: "COUNTED", toolTip: "Measured with tokenCount(for:). May omit framework overhead.",
                accessibilityLabel: "Exactness: counted")
        case .estimated:
            ExactnessBadgeViewModel(exactness: .estimated, text: "~ EST.", toolTip: "Heuristic estimate.", accessibilityLabel: "Exactness: estimated")
        case nil:
            ExactnessBadgeViewModel(
                exactness: nil, text: "NO DATA", toolTip: "No token count for this item.", accessibilityLabel: "Exactness: no data")
        }
    }
}
