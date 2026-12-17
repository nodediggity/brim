import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class CompareSnapshotTests: XCTestCase {
    override func setUpWithError() throws {
        try skipUnlessTheMainDisplayIs2x()
    }

    func test_pickers() {
        assert(pickers(PopoverSamples.compareContent().pickers), named: "compare-pickers")
    }

    func test_pickers_withoutRuns() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let none = ComparePickersPresenter.map(
            runs: [], a: nil, b: nil, numbers: [:], names: [:], simulators: [], locale: Locale(identifier: "en_US"), calendar: calendar)
        assert(pickers(none), named: "compare-pickers-empty")
    }

    func test_banner() {
        let banner = CompareBannerView()
        banner.display(comparison().banner)
        assert(banner, named: "compare-banner")
    }

    func test_cards() {
        let cards = CompareCardsView()
        cards.display(comparison())
        assert(cards, named: "compare-cards")
    }

    func test_table() {
        let table = CompareTableView()
        table.display(comparison().table)
        assert(table, named: "compare-table")
    }

    func test_content() {
        let content = CompareContentView()
        content.display(PopoverSamples.compareContent())
        assert(content, width: 1040, named: "compare-content")
    }

    func test_content_withANote() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let content = CompareContentView()
        content.display(
            CompareContentPresenter.map(
                ComparedRuns(runs: [], a: nil, b: nil, names: [:]), numbers: [:], simulators: [], budget: .default,
                locale: Locale(identifier: "en_US"),
                calendar: calendar))
        assert(content, width: 1040, named: "compare-content-note")
    }

    // MARK: - Helpers

    private func comparison() -> ComparisonViewModel {
        PopoverSamples.compareContent().comparison!
    }

    private func pickers(_ viewModel: ComparePickersViewModel) -> NSView {
        let view = ComparePickersView()
        view.display(viewModel)
        return view
    }

    /// The content at the window's default width; its parts, by default, at that width less the content's padding.
    private func assert(
        _ view: @autoclosure () -> NSView, width: CGFloat = 992, named name: String, record: Bool = false, file: StaticString = #filePath,
        line: UInt = #line
    ) {
        assertSnapshots(of: view, width: width, named: name, record: record, file: file, line: line)
    }
}
