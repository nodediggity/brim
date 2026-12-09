@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

@MainActor
final class InspectorSnapshotTests: XCTestCase {
    func test_contextChart_projectingToTheOverflow() {
        assertChart(of: .tripPlanner, named: "inspector-context-chart")
    }

    func test_contextChart_afterRunningOutOfContext() {
        assertChart(of: .overflowed, named: "inspector-context-chart-overflow")
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")

    private func session(_ sample: PopoverSamples.Sample) -> Session {
        PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0]
    }

    /// The window's content is 1040 wide less 20 of padding on each side.
    private func assertChart(
        of sample: PopoverSamples.Sample, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) {
        let viewModel = ContextChartPresenter.map(session: session(sample), budget: .default, locale: locale)
        assertSnapshots(of: {
            let view = ContextChartView()
            view.display(viewModel)
            return view
        }, width: 1000, named: name, record: record, file: file, line: line)
    }
}
