import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct PopoverViewControllerTests {
    @Test("The content fits its height, 360 wide") func fits() {
        let sut = makeSUT()

        show(rows: 2, in: sut)

        #expect(sut.view.fittingSize.width == 360)
        #expect(sut.scrollView.frame.height == documentHeight(of: sut))
    }

    @Test("With less room the content scrolls so the whole popover fits it") func fitsTheRoom() {
        let sut = makeSUT()
        show(rows: 30, in: sut)

        sut.releaseHeldHeight(within: 400)
        sut.view.layoutSubtreeIfNeeded()

        #expect(sut.view.fittingSize.height == 400)
    }

    private func makeSUT() -> PopoverViewController {
        let sut = PopoverViewController()
        sut.view.layoutSubtreeIfNeeded()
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
