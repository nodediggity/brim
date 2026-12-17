import Cocoa
import XCTest

final class SnapshotHelperTests: XCTestCase {
    func test_snapshotsMatch_whenTheyAreTheSame() {
        XCTAssertTrue(snapshotsMatch(filled(level: 100), filled(level: 100)))
    }

    func test_snapshotsMatch_whenEachChannelDiffersByOneLevel() {
        XCTAssertTrue(snapshotsMatch(filled(level: 100), filled(level: 101)))
    }

    func test_snapshotsDontMatch_whenAChannelDiffersByMore() {
        XCTAssertFalse(snapshotsMatch(filled(level: 100), filled(level: 102)))
    }

    func test_snapshotsDontMatch_whenTheirSizesDiffer() {
        XCTAssertFalse(snapshotsMatch(filled(level: 100), filled(level: 100, size: NSSize(width: 8, height: 5))))
    }

    @MainActor
    func test_snapshotOfAView_drawsItsScrollViewsWithOverlayScrollers() {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.scrollerStyle = .legacy
        let view = NSView()
        view.addSubview(scrollView)
        view.heightAnchor.constraint(equalToConstant: 30).isActive = true

        _ = snapshot(of: view, width: 40, appearance: .light)

        XCTAssertEqual(scrollView.scrollerStyle, .overlay)
    }

    // MARK: - Helpers

    private func filled(level: CGFloat, size: NSSize = NSSize(width: 4, height: 5)) -> Data {
        snapshot(size: size, appearance: .light) { rect in
            NSColor(deviceRed: level / 255, green: level / 255, blue: level / 255, alpha: 1).setFill()
            rect.fill()
        }
    }
}
