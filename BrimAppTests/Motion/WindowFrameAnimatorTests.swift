import BrimCore
import Cocoa
import Testing

@testable import BrimApp

@MainActor
struct WindowFrameAnimatorTests {
    @Test("With no display drawing, the window still lands on its end once the timing's length has passed")
    func noDisplay() async throws {
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 100, height: 100), styleMask: [], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let sut = WindowFrameAnimator()
        sut.makeLink = { view, target, selector in
            let link = view.displayLink(target: target, selector: selector)
            link.isPaused = true
            return link
        }
        let end = NSRect(x: 0, y: 0, width: 100, height: 200)

        sut.animate(window, to: end, Motion.Timing(.easeOut, 0.1))

        try await Task.sleep(for: .milliseconds(300))
        #expect(window.frame == end)
        #expect(!sut.isRunning)
    }
}
