@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

@MainActor
final class InspectorCardsTests: XCTestCase {
    func test_timingBars_giveEachBarItsOwnAccessibilityElement() {
        let viewModel = TimingPresenter.chart(session: session(.firstTokens), locale: locale)
        guard case let .bars(bars) = viewModel.content else { return XCTFail("Expected bars") }
        let view = TimingBarsView(bars, title: viewModel.title)

        XCTAssertEqual(labels(of: view), bars.map(\.accessibilityLabel))
        XCTAssertEqual(bars.count, 3)
    }

    func test_conversation_readsEachRowAsOneSentence() {
        let viewModel = ConversationPresenter.map(session: session(.overflowed), budget: .default, locale: locale)
        let view = ConversationView()
        view.display(viewModel)

        let rows = rowViews(in: view)

        XCTAssertEqual(rows.map { $0.accessibilityLabel() }, viewModel.rows.map(\.accessibilityLabel) + [viewModel.total.accessibilityLabel])
        XCTAssertTrue(rows.allSatisfy { $0.accessibilityChildren()?.isEmpty == true })
    }

    func test_conversation_givesEachMarkItsExactnessTooltip() {
        let viewModel = ConversationPresenter.map(session: session(.tripPlanner), budget: .default, locale: locale)
        let view = ConversationView()
        view.display(viewModel)

        let toolTips = rowViews(in: view).map { row in row.arrangedSubviews.compactMap { $0 as? ExactnessMarkView }.first?.toolTip }

        XCTAssertEqual(toolTips, viewModel.rows.map(\.mark?.toolTip) + [viewModel.total.mark.toolTip])
    }

    func test_content_showsOnlyTheChartOfTheView() {
        let content = InspectorContentStack()
        let session = session(.tripPlanner)

        content.display(InspectorContentPresenter.map(session: session, view: .tokens, budget: .default, locale: locale))
        XCTAssertEqual(shownCharts(in: content), ["ContextChartView"])

        content.display(InspectorContentPresenter.map(session: session, view: .timing, budget: .default, locale: locale))
        XCTAssertEqual(shownCharts(in: content), ["TimingChartView"])
    }

    // MARK: - Helpers

    private func shownCharts(in view: NSView) -> [String] {
        view.subviews.flatMap { subview -> [String] in
            guard !subview.isHidden else { return [] }
            if subview is ContextChartView || subview is TimingChartView { return [String(describing: type(of: subview))] }
            return shownCharts(in: subview)
        }
    }

    private let locale = Locale(identifier: "en_US")

    private func session(_ sample: PopoverSamples.Sample) -> Session {
        PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0]
    }

    private func labels(of view: NSView) -> [String] {
        (view.accessibilityChildren() ?? []).compactMap { ($0 as? NSAccessibilityElement)?.accessibilityLabel() }
    }

    private func rowViews(in view: NSView) -> [InspectorRowView] {
        view.subviews.flatMap { [$0 as? InspectorRowView].compactMap { $0 } + rowViews(in: $0) }
    }
}
