import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class ContextChartViewTests: XCTestCase {
    func test_plot_givesEachSlotItsOwnAccessibilityElement() async {
        let viewModel = chart(of: .overflowed)
        guard case .plot(let plot) = viewModel.content else { return XCTFail("Expected a plot") }
        let view = ContextPlotView(plot)

        let spoken = await spokenElements(in: view)

        XCTAssertEqual(spoken.map(\.name), [plot.accessibilityLabel])
        XCTAssertEqual(spoken.first?.children.map(\.name), plot.slots.map(\.accessibilityLabel))
        XCTAssertEqual(spoken.first?.children.map(\.role), Array(repeating: NSAccessibility.Role.staticText.rawValue, count: 4))
    }

    func test_plot_givesABarItsExactnessTooltip() {
        let viewModel = chart(of: .tripPlanner)
        guard case .plot(let plot) = viewModel.content, case .bar(let bar) = plot.slots[0] else { return XCTFail("Expected a bar first") }
        let view = ContextPlotView(plot)
        view.frame = NSRect(x: 0, y: 0, width: 1000, height: 372)

        let toolTip = view.view(view, stringForToolTip: 0, point: NSPoint(x: 120, y: 30), userData: nil)

        XCTAssertEqual(toolTip, bar.toolTip)
        XCTAssertFalse(toolTip.isEmpty)
    }

    func test_plot_keepsTheFailedRequestsLabelInsideItself_clearOfTheLegendAbove() throws {
        let viewModel = chart(of: .overflowed)
        guard case .plot(let plot) = viewModel.content else { return XCTFail("Expected a plot") }
        let index = try XCTUnwrap(plot.slots.firstIndex { if case .failed = $0 { true } else { false } }, "Expected a failed request")
        let view = ContextPlotView(plot)
        view.frame = NSRect(x: 0, y: 0, width: 1000, height: view.intrinsicContentSize.height)

        let label = try XCTUnwrap(view.failedLabelFrame(ofSlot: index))

        XCTAssertTrue(view.bounds.contains(label), "Expected \(label) inside \(view.bounds)")
        XCTAssertGreaterThanOrEqual(label.minY, view.bounds.maxY - label.height - 1, "Expected it above the bar, at the plot's top")
    }

    // MARK: - Helpers

    private func chart(of sample: PopoverSamples.Sample) -> ContextChartViewModel {
        let session = PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0]
        return ContextChartPresenter.map(session: session, budget: .default, locale: Locale(identifier: "en_US"))
    }
}

extension ContextChartViewModel.Slot {
    fileprivate var accessibilityLabel: String {
        switch self {
        case .bar(let bar): bar.accessibilityLabel
        case .failed(let failed): failed.accessibilityLabel
        case .projected(let projected): projected.accessibilityLabel
        }
    }
}
