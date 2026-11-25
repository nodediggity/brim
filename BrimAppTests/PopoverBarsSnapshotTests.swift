@testable import BrimApp
import BrimCore
import Cocoa
import XCTest

@MainActor
final class PopoverBarsSnapshotTests: XCTestCase {
    func test_header_trackingWithEverySourceState() {
        let header = PopoverHeaderBar()
        header.display(PopoverHeaderPresenter.map(
            host: HostModel(majorVersion: 27, minorVersion: 1, availability: .available),
            sourceHealth: [.log: .running, .probe: .reconnecting(attempt: 1), .demo: .failed(.logFormatNotUnderstood)],
            isPaused: false, locale: locale))

        assert(header, named: "popover-header-tracking")
    }

    func test_header_pausedWithTheModelUnavailable() {
        let header = PopoverHeaderBar()
        header.display(PopoverHeaderPresenter.map(
            host: HostModel(majorVersion: 27, minorVersion: 1, availability: .unavailable(.modelNotReady)),
            sourceHealth: [:], isPaused: true, locale: locale))

        assert(header, named: "popover-header-paused")
    }

    func test_pausedBanner() {
        let banner = PausedBannerBar()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        banner.display(PausedBannerPresenter.map(isPaused: true, pausedAt: Date(timeIntervalSince1970: 70_320), locale: locale, calendar: calendar))

        assert(banner, width: 340, named: "popover-paused-banner")
    }

    // MARK: - Helpers

    private let locale = Locale(identifier: "en_US")

    /// Compares the view's light and dark snapshots with the stored ones, or records them when `record` is set. The header
    /// spans the popover's 360; the banner sits in the content's 10 padding.
    private func assert(_ view: NSView, width: CGFloat = 360, named name: String, record: Bool = false, file: StaticString = #filePath, line: UInt = #line) {
        for (scheme, appearance) in [("light", NSAppearance.light), ("dark", .dark)] {
            let snapshot = snapshot(of: view, width: width, appearance: appearance), name = "\(name)-\(scheme)"
            if record {
                self.record(snapshot: snapshot, named: name, file: file, line: line)
            } else {
                assert(snapshot: snapshot, named: name, file: file, line: line)
            }
        }
    }
}
