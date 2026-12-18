import BrimCore
import Cocoa
import XCTest

@testable import BrimApp

@MainActor
final class PopoverViewControllerTests: XCTestCase {
    func test_content_fitsItsHeight360Wide() {
        let sut = makeSUT()

        show(rows: 2, in: sut)

        XCTAssertEqual(sut.view.fittingSize.width, 360)
        XCTAssertEqual(sut.scrollView.frame.height, documentHeight(of: sut))
    }

    func test_releaseHeldHeight_withLessRoomScrollsTheContentSoTheWholePopoverFits() {
        let sut = makeSUT()
        show(rows: 30, in: sut)

        sut.releaseHeldHeight(within: 400)
        sut.view.layoutSubtreeIfNeeded()

        XCTAssertEqual(sut.view.fittingSize.height, 400)
    }

    // MARK: - Helpers

    private func makeSUT(file: StaticString = #filePath, line: UInt = #line) -> PopoverViewController {
        let sut = PopoverViewController()
        sut.view.layoutSubtreeIfNeeded()
        trackForMemoryLeaks(sut, file: file, line: line)
        return sut
    }

    private func show(rows: Int, in sut: PopoverViewController) {
        sut.content.display(.live(.overview(PopoverSamples.overview(sessions: rows)), endedToday: nil))
        sut.fitContent()
        sut.view.layoutSubtreeIfNeeded()
    }

    private func documentHeight(of sut: PopoverViewController) -> CGFloat {
        sut.scrollView.documentView?.fittingSize.height ?? 0
    }
}
