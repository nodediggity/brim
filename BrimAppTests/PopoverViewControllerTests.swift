@testable import BrimApp
import BrimCore
import Cocoa
import Testing

@MainActor
struct PopoverViewControllerTests {
    @Test("The content fits its height, 360 wide") func fits() {
        let sut = makeSUT()

        show(rows: 2, in: sut)

        #expect(sut.view.fittingSize.width == 360)
        #expect(sut.scrollView.frame.height == documentHeight(of: sut))
    }

    @Test("Beyond 560 the content scrolls") func scrollsBeyond560() {
        let sut = makeSUT()

        show(rows: 30, in: sut)

        #expect(sut.scrollView.frame.height == 560)
        #expect(documentHeight(of: sut) > 560)
    }

    @Test("Fewer rows on the same screen keep the height until it's released") func holdsUntilReleased() {
        let sut = makeSUT()
        show(rows: 6, in: sut)
        let tall = sut.scrollView.frame.height

        show(rows: 2, in: sut)
        #expect(sut.scrollView.frame.height == tall)

        sut.releaseHeldHeight()
        sut.view.layoutSubtreeIfNeeded()
        #expect(sut.scrollView.frame.height < tall)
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
        let sessions = (0..<rows).map {
            SessionRowViewModel(key: Session.Key(processID: ProcessID(pid: $0), session: "s"), title: "App \($0) · session 1")
        }
        sut.content.display(.live(.overview(sessions), endedToday: nil))
        sut.fitContent()
        sut.view.layoutSubtreeIfNeeded()
    }

    private func documentHeight(of sut: PopoverViewController) -> CGFloat {
        sut.scrollView.documentView?.fittingSize.height ?? 0
    }
}
