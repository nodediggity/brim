@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

/// The whole popover with nothing to watch, listening on a simulator, and paused, so its parts are seen together.
@MainActor
final class PopoverSnapshotTests: XCTestCase {
    func test_nothingToWatch() {
        assert(popover(cards: cards()), named: "popover-nothing-to-watch")
    }

    func test_listening() {
        assert(popover(cards: cards(simulators: [device("iPhone 17 Pro")])), named: "popover-listening")
    }

    func test_paused() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let session = SessionRowViewModel(key: Session.Key(processID: ProcessID(pid: 1), session: "s1"), title: "SignalSample · session 1")
        let sut = popover(content: .live(.focus(session), endedToday: nil), isPaused: true)
        sut.banner.display(PausedBannerPresenter.map(isPaused: true, pausedAt: Date(timeIntervalSince1970: 29_940), locale: locale, calendar: calendar))
        assert(sut, named: "popover-paused")
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")

    private func popover(cards: [EmptyStateCard]) -> PopoverViewController {
        popover(content: .live(.empty(cards), endedToday: nil), isPaused: false)
    }

    private func popover(content: PopoverContentViewModel, isPaused: Bool) -> PopoverViewController {
        let sut = PopoverViewController()
        _ = sut.view
        sut.header.display(PopoverHeaderPresenter.map(
            host: HostModel(majorVersion: 27, minorVersion: 0, availability: .available), sourceHealth: [:], isPaused: isPaused, locale: locale))
        sut.banner.display(nil)
        sut.content.display(content)
        sut.menuRows.display(PopoverMenuPresenter.map(isDemoRunning: false, latency: LatencyStatistics(), locale: locale))
        sut.fitContent()
        return sut
    }

    private func assert(_ popover: PopoverViewController, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        popover.fitContent()
        for (scheme, appearance) in [("light", NSAppearance.light), ("dark", .dark)] {
            let snapshot = snapshot(of: popover.view, width: 360, appearance: appearance), name = "\(name)-\(scheme)"
            if record {
                self.record(snapshot: snapshot, named: name, file: file, line: line)
            } else {
                assert(snapshot: snapshot, named: name, file: file, line: line)
            }
        }
    }
}
