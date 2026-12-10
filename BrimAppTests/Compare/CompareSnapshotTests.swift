@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

@MainActor
final class CompareSnapshotTests: XCTestCase {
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

    // MARK: - Helpers

    /// The window's default width less Compare's padding.
    private static let width: CGFloat = 992

    private func comparison() -> ComparisonViewModel {
        PopoverSamples.compareContent().comparison!
    }

    private func pickers(_ viewModel: ComparePickersViewModel) -> NSView {
        let view = ComparePickersView()
        view.display(viewModel)
        return view
    }

    private func assert(
        _ view: @autoclosure () -> NSView, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line
    ) {
        assertSnapshots(of: view, width: Self.width, named: name, record: record, file: file, line: line)
    }
}
