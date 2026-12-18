import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class InspectorExportButtonTests: XCTestCase {
    func test_barsExport_isALabelledExplainedShareIconThatExports() {
        let sut = InspectorBarView()
        trackForMemoryLeaks(sut)
        var exported = 0
        sut.export.onPress = { exported += 1 }

        sut.display(pane())
        sut.export.performClick(nil)

        XCTAssertEqual(exported, 1)
        XCTAssertEqual(sut.export.accessibilityLabel(), "Export Session")
        XCTAssertEqual(sut.export.toolTip, "Save this session's events and a readable summary.")
        XCTAssertNotNil(sut.export.image)
        XCTAssertEqual(sut.export.imagePosition, .imageOnly)
    }

    func test_windowsExport_isALabelledExplainedShareIcon() {
        let sut = InspectorWindowController()
        trackForMemoryLeaks(sut)

        sut.display(.session(pane()))

        XCTAssertEqual(sut.export.accessibilityLabel(), "Export Session")
        XCTAssertEqual(sut.export.toolTip, "Save this session's events and a readable summary.")
        XCTAssertNotNil(sut.export.image)
    }

    // MARK: - Helpers

    private let inputs = PopoverSamples.inputs(numbers: [:])
    private let session = PopoverSamples.aggregator([.tripPlanner]).sessionsByRecentActivity[0]

    private func pane() -> InspectorPaneViewModel {
        InspectorPaneViewModel(
            header: header(),
            content: InspectorContentPresenter.map(session: session, view: .tokens, captureText: false, budget: .default, locale: inputs.locale),
            canCompare: true)
    }

    private func header() -> InspectorHeaderViewModel {
        InspectorHeaderPresenter.map(
            session: session, number: 1, name: "Trip planner chat", simulators: inputs.simulators, host: inputs.host, budget: .default,
            locale: inputs.locale, calendar: inputs.calendar)
    }
}
