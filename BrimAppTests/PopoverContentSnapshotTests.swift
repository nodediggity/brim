@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

@MainActor
final class PopoverContentSnapshotTests: XCTestCase {
    func test_emptyLiveWithTheEndedTodayRow() {
        assert(content(.live(.empty(cards()), endedToday: endedToday)), width: 340, named: "content-empty-live")
    }

    func test_overviewRows() {
        assert(content(.live(.overview([row("Notes · session 2"), row("Mail · session 1")]), endedToday: endedToday)), width: 340, named: "content-overview")
    }

    func test_endedScreenWithNoSessions() {
        assert(content(.ended(back: "Active sessions", sessions: [], emptyText: "No sessions")), width: 340, named: "content-ended-empty")
    }

    func test_menuRows() {
        let menu = PopoverMenuRows()
        menu.display(PopoverMenuPresenter.map(isDemoRunning: false, latency: LatencyStatistics(), locale: Locale(identifier: "en_US")))
        assert(menu, width: 360, named: "menu-rows")
    }

    // MARK: - Helpers

    private let endedToday = EndedTodayRowViewModel(
        title: "Ended today", count: "3 sessions", accessibilityLabel: "Ended today, 3 sessions", accessibilityHint: "Lists today's ended sessions")

    private func row(_ title: String) -> SessionRowViewModel {
        SessionRowViewModel(key: Session.Key(processID: ProcessID(pid: 1), session: SessionID(rawValue: title)), title: title)
    }

    private func content(_ viewModel: PopoverContentViewModel) -> NSView {
        let content = PopoverContentStack()
        content.display(viewModel)
        return content
    }

    private func assert(_ view: @autoclosure () -> NSView, width: CGFloat, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        for (scheme, appearance) in [("light", NSAppearance.light), ("dark", .dark)] {
            let snapshot = snapshot(of: view(), width: width, appearance: appearance), name = "\(name)-\(scheme)"
            if record {
                self.record(snapshot: snapshot, named: name, file: file, line: line)
            } else {
                assert(snapshot: snapshot, named: name, file: file, line: line)
            }
        }
    }
}
