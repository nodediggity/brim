@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

@MainActor
final class ContextChartViewTests: XCTestCase {
    func test_plot_givesEachSlotItsOwnAccessibilityElement() async {
        let viewModel = chart(of: .overflowed)
        guard case let .plot(plot) = viewModel.content else { return XCTFail("Expected a plot") }
        let view = ContextPlotView(plot, title: viewModel.title)

        let spoken = await spokenElements(in: view)

        XCTAssertEqual(spoken.map(\.name), [viewModel.title])
        XCTAssertEqual(spoken.first?.children.map(\.name), plot.slots.map(\.accessibilityLabel))
        XCTAssertEqual(spoken.first?.children.map(\.role), Array(repeating: NSAccessibility.Role.staticText.rawValue, count: 4))
    }

    func test_plot_givesABarItsExactnessTooltip() {
        let viewModel = chart(of: .tripPlanner)
        guard case let .plot(plot) = viewModel.content, case let .bar(bar) = plot.slots[0] else { return XCTFail("Expected a bar first") }
        let view = ContextPlotView(plot, title: viewModel.title)
        view.frame = NSRect(x: 0, y: 0, width: 1000, height: 372)

        let toolTip = view.view(view, stringForToolTip: 0, point: NSPoint(x: 120, y: 30), userData: nil)

        XCTAssertEqual(toolTip, bar.toolTip)
        XCTAssertFalse(toolTip.isEmpty)
    }

    // MARK: - Helpers

    private func chart(of sample: PopoverSamples.Sample) -> ContextChartViewModel {
        let session = PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0]
        return ContextChartPresenter.map(session: session, budget: .default, locale: Locale(identifier: "en_US"))
    }
}

private extension ContextChartViewModel.Slot {
    var accessibilityLabel: String {
        switch self {
        case let .bar(bar): bar.accessibilityLabel
        case let .failed(failed): failed.accessibilityLabel
        case let .projected(projected): projected.accessibilityLabel
        }
    }
}
