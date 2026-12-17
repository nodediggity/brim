import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class InspectorSnapshotTests: XCTestCase {
    override func setUpWithError() throws {
        try skipUnlessTheMainDisplayIs2x()
    }

    func test_contextChart_projectingToTheOverflow() {
        assertChart(of: .tripPlanner, named: "inspector-context-chart")
    }

    func test_contextChart_afterRunningOutOfContext() {
        assertChart(of: .overflowed, named: "inspector-context-chart-overflow")
    }

    func test_timingChart_withoutFirstTokens() {
        assert(timingChart(of: .tripPlanner), width: 1000, named: "inspector-timing-chart")
    }

    func test_timingChart_withFirstTokens() {
        assert(timingChart(of: .firstTokens), width: 1000, named: "inspector-timing-chart-first-tokens")
    }

    func test_conversation_withTheSetupMeasured() {
        assert(conversation(of: .tripPlanner), width: 492, named: "inspector-conversation")
    }

    func test_conversation_afterRunningOutOfContext() {
        assert(conversation(of: .overflowed), width: 492, named: "inspector-conversation-overflow")
    }

    func test_timingTable() {
        assert(timingTable(of: .overflowed), width: 492, named: "inspector-timing-table")
    }

    func test_content_afterRunningOutOfContext() {
        assert(content(of: .overflowed, view: .tokens), width: 1040, named: "inspector-content-overflow")
    }

    func test_content_inTheTimingView() {
        assert(content(of: .tripPlanner, view: .timing), width: 1040, named: "inspector-content-timing")
    }

    func test_capturedText_withCaptureOff() {
        assert(
            capturedText(CapturedTextPresenter.map(session: session(.tripPlanner), captureText: false, locale: locale)),
            width: 492, named: "inspector-captured-text-off")
    }

    func test_capturedText_withoutText() {
        assert(
            capturedText(CapturedTextPresenter.map(session: session(.tripPlanner), captureText: true, locale: locale)),
            width: 492, named: "inspector-captured-text-empty")
    }

    func test_capturedText_withARowOpen() {
        let rows: [CapturedTextViewModel.Row] = [
            .init(
                number: "#1", preview: "Plan a three-day trip to Lisbon for two, mid-range budget, with one day trip out of the city.",
                accessibilityLabel: "Request 1",
                passages: [
                    .init(title: "Prompt", text: "Plan a three-day trip to Lisbon for two, mid-range budget, with one day trip out of the city."),
                    .init(
                        title: "Response",
                        text:
                            "Day 1: Alfama and the castle, then dinner in Bairro Alto.\nDay 2: a day trip to Sintra.\nDay 3: Belém and the riverfront."
                    ),
                ],
                truncation: "Cut to 4,096 characters per field."),
            .init(
                number: "#2", preview: "Swap day 2 for something by the sea.", accessibilityLabel: "Request 2",
                passages: [.init(title: "Prompt", text: "Swap day 2 for something by the sea.")], truncation: nil),
            .init(
                number: "#3", preview: "Day 2: Cascais by train.", accessibilityLabel: "Request 3",
                passages: [.init(title: "Response", text: "Day 2: Cascais by train.")], truncation: nil),
        ]
        assert(
            capturedText(.on(.init(session: Session.Key(pid: 7, session: "7-1"), title: "Captured text", emptyText: nil, rows: rows)), opening: 0),
            width: 492, named: "inspector-captured-text")
    }

    func test_placeholder() {
        let placeholder = InspectorPlaceholderView()
        placeholder.display(
            InspectorPlaceholderViewModel(
                windowTitle: "Inspector", title: "No session", text: "Pick a session in Brim's menu, then choose Open Inspector."))
        assert(placeholder, width: 860, named: "inspector-placeholder")
    }

    // MARK: - Helpers

    /// The window's default width.
    private func content(of sample: PopoverSamples.Sample, view: InspectorView) -> NSView {
        let content = InspectorContentStack()
        content.display(InspectorContentPresenter.map(session: session(sample), view: view, captureText: false, budget: .default, locale: locale))
        return content
    }

    private func assert(
        _ view: @autoclosure () -> NSView, width: CGFloat, named name: String, record: Bool = false, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        assertSnapshots(of: view, width: width, named: name, record: record, file: file, line: line)
    }

    private func timingChart(of sample: PopoverSamples.Sample) -> NSView {
        let view = TimingChartView()
        view.display(TimingPresenter.chart(session: session(sample), locale: locale), updating: false, motion: MotionPlayer())
        return view
    }

    /// The lower cards share the content's width less 16 between them.
    private func conversation(of sample: PopoverSamples.Sample) -> NSView {
        let view = ConversationView()
        view.display(ConversationPresenter.map(session: session(sample), budget: .default, locale: locale))
        return view
    }

    private func capturedText(_ viewModel: CapturedTextViewModel, opening row: Int? = nil) -> NSView {
        let view = CapturedTextView()
        view.display(viewModel)
        if let row { view.rows[row].disclosure.performClick(nil) }
        return view
    }

    private func timingTable(of sample: PopoverSamples.Sample) -> NSView {
        let view = TimingTableView()
        view.display(TimingPresenter.table(session: session(sample), locale: locale))
        return view
    }

    private let locale = Locale(identifier: "en_US")

    private func session(_ sample: PopoverSamples.Sample) -> Session {
        PopoverSamples.aggregator([sample]).sessionsByRecentActivity[0]
    }

    /// The window's content is 1040 wide less 20 of padding on each side.
    private func assertChart(
        of sample: PopoverSamples.Sample, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) {
        let viewModel = ContextChartPresenter.map(session: session(sample), budget: .default, locale: locale)
        assertSnapshots(
            of: {
                let view = ContextChartView()
                view.display(viewModel, updating: false, motion: MotionPlayer())
                return view
            }, width: 1000, named: name, record: record, file: file, line: line)
    }
}
