import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class InspectorCardsTests: XCTestCase {
    func test_timingBars_giveEachBarItsOwnAccessibilityElement() async {
        let viewModel = TimingPresenter.chart(session: session(.firstTokens), locale: locale)
        guard case .bars(let bars) = viewModel.content else { return XCTFail("Expected bars") }
        let view = TimingBarsView(bars, title: viewModel.title)

        let spoken = await spokenElements(in: view)

        XCTAssertEqual(spoken.first?.children.map(\.name), bars.map(\.accessibilityLabel))
        XCTAssertEqual(spoken.first?.children.map(\.role), Array(repeating: NSAccessibility.Role.staticText.rawValue, count: 3))
    }

    func test_timingBars_keepAWidthWithManyBars() {
        let bars = (1...200).map {
            TimingChartViewModel.Bar(number: "\($0)", duration: "1.0 s", height: 1, firstTokenShare: nil, accessibilityLabel: "Request \($0)")
        }
        let view = TimingBarsView(bars, title: "Time per request")
        view.frame = NSRect(x: 0, y: 0, width: 820, height: 320)

        let frames = (view.accessibilityChildren() ?? []).compactMap { ($0 as? NSAccessibilityElement)?.accessibilityFrameInParentSpace() }

        XCTAssertEqual(frames.count, 200)
        XCTAssertTrue(frames.allSatisfy { $0.width > 0 && $0.minX >= 0 && $0.maxX <= 820 }, "\(frames.prefix(3))")
    }

    func test_timingTable_readsEachRowAsOneSentence() async {
        let viewModel = TimingPresenter.table(session: session(.firstTokens), locale: locale)
        let view = TimingTableView()
        view.display(viewModel)

        let sentences = await spokenElements(in: view).flatMap(\.all).filter { $0.role == NSAccessibility.Role.staticText.rawValue }.map(\.name)

        XCTAssertEqual(sentences.filter { $0.hasPrefix("Request") }, viewModel.rows.map(\.accessibilityLabel))
        XCTAssertFalse(viewModel.rows.isEmpty)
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

        content.display(InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: locale))
        XCTAssertEqual(shownCharts(in: content), ["ContextChartView"])

        content.display(InspectorContentPresenter.map(session: session, view: .timing, captureText: false, budget: .default, locale: locale))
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

    private func rowViews(in view: NSView) -> [InspectorRowView] {
        view.subviews.flatMap { [$0 as? InspectorRowView].compactMap { $0 } + rowViews(in: $0) }
    }
}
