import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct InspectorExportButtonTests {
    @Test("The bar's Export is a share icon, labelled and explained, that exports") func bar() {
        let sut = InspectorBarView()
        var exported = 0
        sut.onExport = { exported += 1 }

        sut.display(header(), view: .tokens, canCompare: true, session: session.key)
        sut.export.performClick(nil)

        #expect(exported == 1)
        #expect(sut.export.accessibilityLabel() == "Export Session")
        #expect(sut.export.toolTip == "Save this session's events and a readable summary.")
        #expect(sut.export.image != nil)
        #expect(sut.export.imagePosition == .imageOnly)
    }

    @Test("The window's Export is a share icon, labelled and explained") func window() {
        let sut = InspectorWindowController()
        let header = header()

        sut.display(
            .session(
                InspectorPaneViewModel(
                    header: header, view: .tokens,
                    content: InspectorContentPresenter.map(
                        session: session, view: .tokens, captureText: false, budget: .default, locale: inputs.locale),
                    canCompare: true)))

        #expect(sut.export.accessibilityLabel() == "Export Session")
        #expect(sut.export.toolTip == "Save this session's events and a readable summary.")
        #expect(sut.export.image != nil)
    }

    private let inputs = PopoverSamples.inputs(numbers: [:])
    private let session = PopoverSamples.aggregator([.tripPlanner]).sessionsByRecentActivity[0]

    private func header() -> InspectorHeaderViewModel {
        InspectorHeaderPresenter.map(
            session: session, number: 1, name: "Trip planner chat", simulators: inputs.simulators, host: inputs.host, budget: .default,
            locale: inputs.locale, calendar: inputs.calendar)
    }
}
